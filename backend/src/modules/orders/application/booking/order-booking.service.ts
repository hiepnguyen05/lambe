import {
  BadRequestException,
  ConflictException,
  Logger,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';
import { createHash } from 'node:crypto';
import { bookingIds, sameBookingIds } from '../../domain/booking-basket.policy';
import { JwtService } from '@nestjs/jwt';
import { Prisma } from '@prisma/client';
import type { RequestMetadata } from '../../../../common/http/types/request-metadata.type';
import { AuditService } from '../../../../infrastructure/audit/audit.service';
import { PrismaService } from '../../../../infrastructure/persistence/postgres/prisma.service';
import { ChatService } from '../../../chat/application/chat.service';
import type { CreateOrderDto, OrderQuoteDto } from '../../dto/order.dto';
import { providerResponseDeadline } from '../../domain/booking-calendar.policy';
import { OrderEligibilityService } from '../order-eligibility.service';
import {
  createdOrderInclude,
  presentForCustomer,
} from '../persistence/order.presenter';
import { OrderNotificationRelayService } from '../notifications/order-notification-relay.service';
import { BookingCalendarService } from '../scheduling/booking-calendar.service';
import { VoucherService } from '../pricing/voucher.service';
import { OsrmRoutingService } from '../tracking/osrm-routing.service';
import { calculateTravelFee } from '../../domain/travel-fee.policy';
import { calculateDistanceKm } from '../../../../common/utils/distance.util';
import { ObservabilityMetrics } from '../../../../infrastructure/observability/observability-metrics.service';

interface BookingQuoteToken {
  purpose: 'booking-quote';
  customerId: string;
  requestHash: string;
  providerPriceAmount: number;
  itemsHash?: string;
  travelDistanceKm: number;
  distanceSource: string;
  travelFeeAmount: number;
  totalAmount: number;
  origin: { latitude: number; longitude: number };
  addressHash: string;
}

function addressHash(address: {
  label: string;
  addressLine: string;
  latitude: number;
  longitude: number;
  provinceName?: string | null;
  districtName?: string | null;
  wardName?: string | null;
  streetLine?: string | null;
  note?: string | null;
}): string {
  return createHash('sha256')
    .update(
      JSON.stringify([
        address.label,
        address.addressLine,
        address.latitude,
        address.longitude,
        address.provinceName ?? null,
        address.districtName ?? null,
        address.wardName ?? null,
        address.streetLine ?? null,
        address.note ?? null,
      ]),
    )
    .digest('hex');
}

function itemSnapshotsHash(items: unknown): string {
  return createHash('sha256')
    .update(JSON.stringify(items ?? []))
    .digest('hex');
}

function basketHashFields(dto: OrderQuoteDto) {
  const ids = bookingIds(dto.providerServiceId, dto.providerServiceIds);
  return ids.length === 1
    ? { providerServiceId: ids[0] }
    : { providerServiceId: ids[0], providerServiceIds: ids };
}

function quoteRequestHash(dto: OrderQuoteDto): string {
  return createHash('sha256')
    .update(
      JSON.stringify({
        ...basketHashFields(dto),
        memberId: null,
        customerAddressId: dto.customerAddressId ?? null,
        inlineAddress: dto.inlineAddress
          ? addressHash(dto.inlineAddress)
          : null,
        bookingType: dto.bookingType,
        scheduledAt: dto.scheduledAt
          ? new Date(dto.scheduledAt).toISOString()
          : null,
        voucherCode: dto.voucherCode?.trim().toUpperCase() || null,
      }),
    )
    .digest('hex');
}

export function bookingRequestHash(
  dto: CreateOrderDto,
  retryOfOrderId?: string,
): string {
  if (
    dto.scheduledAt !== undefined &&
    (dto.bookingType === 'ASAP' ||
      typeof dto.scheduledAt !== 'string' ||
      !Number.isFinite(Date.parse(dto.scheduledAt)))
  )
    throw new BadRequestException('scheduledAt không hợprepared lệ.');
  return createHash('sha256')
    .update(
      JSON.stringify({
        ...basketHashFields(dto),
        memberId: null,
        customerAddressId: dto.customerAddressId ?? null,
        inlineAddress: dto.inlineAddress ?? null,
        contactName: dto.contactName ?? null,
        contactPhone: dto.contactPhone ?? null,
        bookingType: dto.bookingType,
        scheduledAt: dto.scheduledAt
          ? new Date(dto.scheduledAt).toISOString()
          : null,
        customerNote: dto.customerNote?.trim() || null,
        voucherCode: dto.voucherCode?.trim().toUpperCase() || null,
        ...(dto.aiBookingSource && !retryOfOrderId
          ? {
              aiBookingSource: [
                dto.aiBookingSource.conversationId,
                dto.aiBookingSource.clientMessageId,
              ],
            }
          : {}),
        ...(retryOfOrderId ? { retryOfOrderId } : {}),
      }),
    )
    .digest('hex');
}

type PreparedBooking = Awaited<ReturnType<OrderEligibilityService['prepare']>>;

function bookingServiceName(prepared: PreparedBooking) {
  return (
    prepared.items?.map((item) => item.serviceName).join(' + ') ??
    prepared.providerService.service.name
  );
}

function voucherInput(prepared: PreparedBooking, travelFeeAmount: number) {
  return {
    providerId: prepared.providerService.providerId,
    serviceId: prepared.providerService.serviceId,
    servicePriceAmount: prepared.servicePriceAmount,
    serviceFloorAmount:
      prepared.serviceFloorAmount ??
      prepared.providerService.service.minPriceAmount,
    items: prepared.voucherItems,
    travelFeeAmount,
  };
}

@Injectable()
export class OrderBookingService {
  private readonly logger = new Logger(OrderBookingService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly eligibility: OrderEligibilityService,
    private readonly calendar: BookingCalendarService,
    private readonly audit: AuditService,
    private readonly chat: ChatService,
    private readonly vouchers: VoucherService,
    private readonly routing: OsrmRoutingService,
    private readonly jwt: JwtService,
    @Optional() private readonly metrics?: ObservabilityMetrics,
    @Optional()
    private readonly notificationRelay?: OrderNotificationRelayService,
  ) {}

  async quote(customerId: string, dto: OrderQuoteDto) {
    let prepared = await this.eligibility.prepare(customerId, dto);
    const distanceMeters = await this.routing.getDistanceMeters(
      prepared.travelOrigin,
      prepared.address,
    );
    const travelDistanceKm =
      distanceMeters !== null
        ? Math.ceil(distanceMeters / 100) / 10
        : prepared.travelDistanceKm;
    const travelFeeAmount = calculateTravelFee(travelDistanceKm);
    const price = await this.vouchers.price(
      customerId,
      dto.voucherCode,
      voucherInput(prepared, travelFeeAmount),
    );
    if (
      prepared.reason === 'PROVIDER_NOT_ACCEPTING_ORDERS' &&
      price.commissionAmount < prepared.commissionAmount
    ) {
      prepared = await this.eligibility.prepare(customerId, dto, {
        commissionAmountOverride: price.commissionAmount,
      });
    }
    const quoteToken = prepared.available
      ? await this.jwt.signAsync(
          {
            purpose: 'booking-quote',
            customerId,
            requestHash: quoteRequestHash(dto),
            providerPriceAmount: prepared.servicePriceAmount,
            itemsHash: itemSnapshotsHash(prepared.items),
            travelDistanceKm,
            distanceSource:
              distanceMeters !== null ? 'OSRM' : 'CONSERVATIVE_DISTANCE',
            travelFeeAmount,
            totalAmount: price.totalAmount,
            origin: prepared.travelOrigin,
            addressHash: addressHash(prepared.address),
          } satisfies BookingQuoteToken,
          { expiresIn: '5m', audience: 'booking-quote' },
        )
      : null;
    return {
      success: true,
      data: {
        bookingType: dto.bookingType,
        scheduledAt:
          dto.bookingType === 'SCHEDULED' ? prepared.serviceTime : null,
        expectedStartAt: prepared.serviceTime,
        expectedEndAt: prepared.expectedEndAt,
        provider: {
          id: prepared.providerService.providerId,
          displayName: prepared.providerService.provider.displayName,
        },
        providerServiceId: prepared.providerService.id,
        serviceName: bookingServiceName(prepared),
        items: prepared.items,
        servicePriceAmount: prepared.servicePriceAmount,
        travelFeeAmount,
        travelDistanceKm,
        distanceSource:
          distanceMeters !== null ? 'OSRM' : 'CONSERVATIVE_DISTANCE',
        quoteToken,
        subtotalAmount: price.subtotalAmount,
        discountAmount: price.discountAmount,
        voucherCode: price.voucherCode,
        voucherIssuer: price.voucherIssuer,
        totalAmount: price.totalAmount,
        currencyCode: prepared.providerService.service.currencyCode,
        durationMinutes: prepared.durationMinutes,
        distanceKm: prepared.distanceKm,
        available: prepared.available,
        reason: prepared.reason,
        suggestedSlots: prepared.suggestedSlots,
        estimateSource: prepared.estimateSource,
        requiresProviderConfirmation: true,
      },
    };
  }

  async create(
    customerId: string,
    dto: CreateOrderDto,
    request: RequestMetadata,
    idempotencyKey: string,
    retryOfOrderId?: string,
  ) {
    if (!/^[a-zA-Z0-9_-]{8,128}$/.test(idempotencyKey ?? ''))
      throw new BadRequestException(
        'Cần Idempotency-Key từ 8 đến 128 ký tự chữ, số, _ hoặc -.',
      );
    const hash = bookingRequestHash(dto, retryOfOrderId);
    dto = {
      ...dto,
      providerServiceId: bookingIds(
        dto.providerServiceId,
        dto.providerServiceIds,
      )[0],
    };

    // Parallel pre-tx checks: verify quoteToken, resolve target offering & capture ASAP live origin
    // before acquiring database advisory locks.
    const expectedQuoteHash = quoteRequestHash(dto);
    const [preloaded, verifiedQuote] = await Promise.all([
      this.prisma.providerService
        .findUnique({
          where: { id: dto.providerServiceId },
          select: { providerId: true, serviceId: true },
        })
        .then(async (row) => {
          if (!row) return { target: null, liveOrigin: undefined };
          try {
            const liveOrigin = await this.eligibility.captureOrigin(
              dto,
              row.providerId,
            );
            return { target: row, liveOrigin };
          } catch (err: unknown) {
            return { target: row, liveOrigin: { error: err } as const };
          }
        }),
      this.jwt
        .verifyAsync<BookingQuoteToken>(dto.quoteToken, {
          audience: 'booking-quote',
        })
        .catch(() => null),
    ]);
    const target = preloaded.target;
    const liveOrigin = preloaded.liveOrigin;

    const { order, notification, attributedToAi } =
      await this.prisma.$transaction(
        async (tx) => {
          // Serialize retries for this customer, then provider, then order/wallet throughout the module.
          await tx.$queryRaw(
            Prisma.sql`SELECT pg_advisory_xact_lock(hashtextextended(${`booking:${customerId}`}, 0))::text AS locked`,
          );
          const previous = await tx.serviceOrder.findUnique({
            where: {
              customerId_clientRequestId: {
                customerId,
                clientRequestId: idempotencyKey,
              },
            },
            include: createdOrderInclude,
          });
          if (previous) {
            if (previous.requestHash !== hash)
              throw new ConflictException({
                code: 'IDEMPOTENCY_KEY_REUSED',
                message: 'Idempotency-Key đã dùng cho nội dung đặt lịch khác.',
              });
            return { order: previous };
          }
          if (liveOrigin && 'error' in liveOrigin) {
            throw liveOrigin.error;
          }
          if (!verifiedQuote) {
            throw new ConflictException({
              code: 'QUOTE_EXPIRED',
              message: 'Báo giá đã hết hạn. Vui lòng lấy báo giá mới.',
            });
          }
          const quoted = verifiedQuote;
          if (
            quoted.purpose !== 'booking-quote' ||
            quoted.customerId !== customerId ||
            quoted.requestHash !== expectedQuoteHash ||
            !Number.isFinite(quoted.travelDistanceKm) ||
            quoted.travelDistanceKm < 0 ||
            !quoted.origin ||
            !['OSRM', 'CONSERVATIVE_DISTANCE'].includes(quoted.distanceSource)
          )
            throw new ConflictException({
              code: 'QUOTE_MISMATCH',
              message: 'Nội dung đơn khác báo giá đã xác nhận.',
            });
          if (!target)
            throw new NotFoundException('Không tìm thấy dịch vụ của thợ.');
          let retryServiceIds: string[] | undefined;
          let matchedRetrySource: {
            bookingGroupId: string;
            bookingAttempt: number;
          } | null = null;
          if (retryOfOrderId) {
            const retrySource = await this.loadRetrySource(
              tx,
              retryOfOrderId,
              customerId,
              target.providerId,
            );
            retryServiceIds = retrySource.items?.length
              ? retrySource.items.map((item) => item.serviceId)
              : [retrySource.providerService.serviceId];
            matchedRetrySource = retrySource;
          }
          await this.calendar.lockProvider(tx, target.providerId);
          const now = new Date();
          await this.calendar.releaseExpired(tx, target.providerId, now);
          const [pendingCount, customer, initialPrepared] = await Promise.all([
            tx.serviceOrder.count({
              where: {
                customerId,
                status: 'PENDING_PROVIDER',
                providerResponseDeadlineAt: { gt: now },
              },
            }),
            tx.user.findUniqueOrThrow({
              where: { id: customerId },
              select: { fullName: true, phone: true },
            }),
            this.eligibility.prepare(customerId, dto, {
              tx,
              originSnapshot: liveOrigin,
            }),
          ]);
          if (pendingCount >= 3)
            throw new ConflictException({
              code: 'TOO_MANY_PENDING_ORDERS',
              message:
                'Bạn đang có 3 yêu cầu chờ phản hồi. Hãy xử lý trước khi đặt tiếprepared.',
            });
          let prepared = initialPrepared;
          if (
            retryServiceIds &&
            !sameBookingIds(
              retryServiceIds,
              prepared.items?.map((item) => item.serviceId) ?? [
                prepared.providerService.serviceId,
              ],
            )
          ) {
            throw new ConflictException(
              'Dịch vụ mới không khớprepared đơn trước.',
            );
          }
          if (
            (quoted.itemsHash ||
              bookingIds(dto.providerServiceId, dto.providerServiceIds).length >
                1) &&
            quoted.itemsHash !== itemSnapshotsHash(prepared.items)
          ) {
            throw new ConflictException({
              code: 'QUOTE_CHANGED',
              message: 'Dịch vụ đã thay đổi. Vui lòng lấy báo giá mới.',
            });
          }
          const originMovedKm = calculateDistanceKm(
            prepared.travelOrigin,
            quoted.origin,
          );
          if (originMovedKm > 0.5)
            throw new ConflictException({
              code: 'QUOTE_CHANGED',
              message: 'Vị trí thợ đã thay đổi. Vui lòng lấy báo giá mới.',
            });
          if (prepared.servicePriceAmount !== quoted.providerPriceAmount)
            throw new ConflictException({
              code: 'QUOTE_CHANGED',
              message: 'Giá dịch vụ đã thay đổi. Vui lòng lấy báo giá mới.',
            });
          if (addressHash(prepared.address) !== quoted.addressHash)
            throw new ConflictException({
              code: 'QUOTE_CHANGED',
              message: 'Địa chỉ đã thay đổi. Vui lòng lấy báo giá mới.',
            });
          const price = await this.vouchers.price(
            customerId,
            dto.voucherCode,
            voucherInput(prepared, quoted.travelFeeAmount),
            tx,
            true,
          );
          if (
            prepared.reason === 'PROVIDER_NOT_ACCEPTING_ORDERS' &&
            price.commissionAmount < prepared.commissionAmount
          ) {
            prepared = await this.eligibility.prepare(customerId, dto, {
              tx,
              commissionAmountOverride: price.commissionAmount,
              originSnapshot: liveOrigin,
            });
          }
          if (
            price.totalAmount !== quoted.totalAmount ||
            (quoted.itemsHash !== undefined &&
              quoted.itemsHash !== itemSnapshotsHash(prepared.items)) ||
            calculateTravelFee(quoted.travelDistanceKm) !==
              quoted.travelFeeAmount
          )
            throw new ConflictException({
              code: 'QUOTE_CHANGED',
              message: 'Báo giá đã thay đổi. Vui lòng lấy báo giá mới.',
            });
          this.eligibility.assertAvailable(prepared);
          if (
            !this.eligibility.canReceiveNewOrder(
              prepared.providerService.provider.wallet,
              price.commissionAmount,
            )
          )
            throw new ConflictException(
              'Ví thợ không đủ điều kiện nhận đơn với giá đã chốt.',
            );
          const created = await this.createOrderRecord(tx, {
            customerId,
            providerId: target.providerId,
            dto,
            idempotencyKey,
            hash,
            matchedRetrySource,
            prepared,
            customer,
            quoted,
            price,
            now,
          });
          if (price.voucherId) {
            await tx.voucherRedemption.create({
              data: {
                voucherId: price.voucherId,
                customerId,
                orderId: created.id,
                amount: price.discountAmount,
              },
            });
          }
          const attributedToAi =
            dto.aiBookingSource && !retryOfOrderId
              ? await this.recordAiBooking(
                  tx,
                  customerId,
                  created.id,
                  prepared.providerService.id,
                  dto.aiBookingSource,
                )
              : false;
          created.conversationId = await this.chat.attachOrder(tx, created, {
            providerUserId: prepared.providerService.provider.userId,
            isNewOrder: true,
          });
          const recipientId = prepared.providerService.provider.userId;
          const [, notice] = await Promise.all([
            this.audit.record(
              {
                actorUserId: customerId,
                action: 'SERVICE_ORDER_CREATED',
                resourceType: 'ServiceOrder',
                resourceId: created.id,
                result: 'SUCCESS',
                metadata: { bookingType: dto.bookingType },
              },
              request,
              tx,
            ),
            tx.orderNotification.create({
              data: {
                userId: recipientId,
                orderId: created.id,
                event: 'ORDER_REQUESTED',
              },
              select: { id: true },
            }),
          ]);
          return {
            order: created,
            notification: { recipientId, id: notice.id },
            attributedToAi,
          };
        },
        { maxWait: 5000, timeout: 10000 },
      );
    if (order.conversationId) {
      this.chat.notifyOrderAttached(order.conversationId);
    }
    if (notification) {
      this.logger.debug({
        event: 'booking.committed',
        orderId: order.id,
        at: Date.now(),
      });
      void this.notificationRelay?.publishNow(
        notification.recipientId,
        notification.id ?? undefined,
        order.id,
      );
    }
    if (notification && retryOfOrderId)
      this.metrics?.recordEvent('rematch', 'selected');
    if (attributedToAi)
      this.metrics?.recordEvent('ai.booking', dto.bookingType);
    return {
      success: true,
      message: 'Đã gửi yêu cầu đặt dịch vụ tới nhà cung cấprepared.',
      data: presentForCustomer(order),
    };
  }

  private async loadRetrySource(
    tx: Prisma.TransactionClient,
    retryOfOrderId: string,
    customerId: string,
    providerId: string,
  ) {
    const retrySource = await tx.serviceOrder.findFirst({
      where: { id: retryOfOrderId, customerId },
      select: {
        id: true,
        status: true,
        bookingGroupId: true,
        bookingAttempt: true,
        providerService: { select: { serviceId: true } },
        items: { select: { serviceId: true } },
      },
    });
    if (!retrySource)
      throw new NotFoundException('Không tìm thấy đơn cần đặt lại.');
    if (!['REJECTED', 'EXPIRED'].includes(retrySource.status))
      throw new ConflictException('Đơn chưa đủ điều kiện tìm thợ khác.');
    const [latest, tried] = await Promise.all([
      tx.serviceOrder.findFirst({
        where: { bookingGroupId: retrySource.bookingGroupId },
        orderBy: { bookingAttempt: 'desc' },
        select: { id: true },
      }),
      tx.serviceOrder.count({
        where: {
          bookingGroupId: retrySource.bookingGroupId,
          providerId,
        },
      }),
    ]);
    if (latest?.id !== retrySource.id)
      throw new ConflictException('Đã có lần đặt mới cho nhu cầu này.');

    if (tried)
      throw new ConflictException('Chuyên viên này đã được thử trước đó.');
    return retrySource;
  }

  private async createOrderRecord(
    tx: Prisma.TransactionClient,
    {
      customerId,
      providerId,
      dto,
      idempotencyKey,
      hash,
      matchedRetrySource,
      prepared,
      customer,
      quoted,
      price,
      now,
    }: {
      customerId: string;
      providerId: string;
      dto: CreateOrderDto;
      idempotencyKey: string;
      hash: string;
      matchedRetrySource: {
        bookingGroupId: string;
        bookingAttempt: number;
      } | null;
      prepared: PreparedBooking;
      customer: { fullName: string | null; phone: string };
      quoted: BookingQuoteToken;
      price: Awaited<ReturnType<VoucherService['price']>>;
      now: Date;
    },
  ) {
    const contactName =
      dto.contactName ?? prepared.address.contactName ?? customer.fullName;
    if (!contactName)
      throw new BadRequestException('Cần họ tên người nhận dịch vụ.');
    const deadline = providerResponseDeadline(
      dto.bookingType,
      now,
      prepared.serviceTime,
    );
    const createdRecord = await tx.serviceOrder.create({
      data: {
        ...(matchedRetrySource
          ? {
              bookingGroupId: matchedRetrySource.bookingGroupId,
              bookingAttempt: matchedRetrySource.bookingAttempt + 1,
            }
          : {}),
        customerId,
        providerId,
        providerDisplayName: prepared.providerService.provider.displayName,
        providerAvatarUrl: prepared.providerService.provider.avatarUrl,
        providerServiceId: prepared.providerService.id,
        customerAddressId: prepared.address.id || null,
        bookingType: dto.bookingType,
        scheduledAt:
          dto.bookingType === 'SCHEDULED' ? prepared.serviceTime : null,
        expectedStartAt: prepared.serviceTime,
        expectedEndAt: prepared.expectedEndAt,
        clientRequestId: idempotencyKey,
        requestHash: hash,
        serviceName: bookingServiceName(prepared),
        ...(prepared.items?.length
          ? { items: { create: prepared.items } }
          : {}),
        servicePriceAmount: prepared.servicePriceAmount,
        travelFeeAmount: quoted.travelFeeAmount,
        travelDistanceKm: quoted.travelDistanceKm,
        distanceSource: quoted.distanceSource,
        subtotalAmount: price.subtotalAmount,
        discountAmount: price.discountAmount,
        voucherCode: price.voucherCode,
        voucherIssuer: price.voucherIssuer,
        platformFundedAmount: price.platformFundedAmount,
        providerFundedAmount: price.providerFundedAmount,
        totalAmount: price.totalAmount,
        currencyCode: prepared.providerService.service.currencyCode,
        durationMinutes: prepared.durationMinutes,
        commissionRateBps: prepared.commissionRateBps,
        commissionAmount: price.commissionAmount,
        addressLabel: prepared.address.label,
        addressLine: prepared.address.addressLine,
        addressProvinceName: prepared.address.provinceName,
        addressDistrictName: prepared.address.districtName,
        addressWardName: prepared.address.wardName,
        addressStreetLine: prepared.address.streetLine,
        addressLatitude: prepared.address.latitude,
        addressLongitude: prepared.address.longitude,
        contactName,
        contactPhone:
          dto.contactPhone ?? prepared.address.contactPhone ?? customer.phone,
        addressNote: prepared.address.note,
        customerNote: dto.customerNote,
        providerResponseDeadlineAt: deadline,
        calendarBlock: {
          create: {
            providerId,
            startAt: prepared.reservedStartAt,
            endAt: prepared.expectedEndAt,
            addressLatitude: prepared.address.latitude,
            addressLongitude: prepared.address.longitude,
            holdExpiresAt: deadline,
          },
        },
        statusHistory: {
          create: { toStatus: 'PENDING_PROVIDER', actorUserId: customerId },
        },
      },
      include: {
        statusHistory: createdOrderInclude.statusHistory,
        items: createdOrderInclude.items,
      },
    });
    // These snapshots were already validated/read under the booking lock.
    return {
      ...createdRecord,
      provider: {
        id: prepared.providerService.provider.id,
        userId: prepared.providerService.provider.userId,
        displayName: prepared.providerService.provider.displayName,
        avatarUrl: prepared.providerService.provider.avatarUrl,
        serviceRadiusKm: prepared.providerService.provider.serviceRadiusKm,
      },
      customer: { id: customerId, ...customer },
      providerService: {
        id: prepared.providerService.id,
        serviceId: prepared.providerService.serviceId,
        service: {
          id: prepared.providerService.serviceId,
          iconUrl: prepared.providerService.service.iconUrl,
          coverImageUrl: prepared.providerService.service.coverImageUrl,
          category: prepared.providerService.service.category,
        },
      },
    };
  }

  private async recordAiBooking(
    tx: Prisma.TransactionClient,
    customerId: string,
    orderId: string,
    providerServiceId: string,
    source: NonNullable<CreateOrderDto['aiBookingSource']>,
  ) {
    // Lock the matching message through the event insert so a concurrent
    // conversation deletion cannot invalidate the event's foreign key.
    const recommendation = JSON.stringify({
      nextActions: [{ type: 'CREATE_QUOTE' }],
      suggestedProviders: [
        { available: true, service: { id: providerServiceId } },
      ],
    });
    const [message] = await tx.$queryRaw<{ id: string }[]>`
      SELECT m.id
      FROM ai_messages AS m
      JOIN ai_conversations AS c ON c.id = m."conversationId"
      WHERE c."userId" = ${customerId}
        AND m."conversationId" = ${source.conversationId}
        AND m."clientMessageId" = ${source.clientMessageId}
        AND m.role = 'user'
        AND m.result @> ${recommendation}::jsonb
      FOR KEY SHARE OF m
    `;
    if (!message) return false;
    await tx.aiActionEvent.create({
      data: {
        userId: customerId,
        messageId: message.id,
        actionType: 'BOOKING_CREATED',
        targetId: orderId,
      },
    });
    return true;
  }
}
