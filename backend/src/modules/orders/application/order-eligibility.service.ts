import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { BookingType, Prisma } from '@prisma/client';
import {
  PROVIDER_LOCATION_STORE,
  type ProviderLocationStore,
} from '../../../infrastructure/location/provider-location.store';
import { PrismaService } from '../../../infrastructure/persistence/postgres/prisma.service';
import { calculateDistanceKm } from '../../../common/utils/distance.util';
import type { OrderQuoteDto } from '../dto/order.dto';
import { resolveOrderTime } from '../domain/order-time.policy';
import {
  assessSlot,
  suggestSlots,
  MINUTE,
  DAY,
  travelMinutes,
  PREPARATION_MINUTES,
  ASAP_RESPONSE_MINUTES,
  SCHEDULE_LEAD_MINUTES,
} from '../domain/booking-calendar.policy';
import { BookingCalendarService } from './scheduling/booking-calendar.service';
import { hasReceivingBalance } from '../../providers/domain/provider-receiving.policy';
import {
  calculateTravelFee,
  estimateTravelDistanceKm,
} from '../domain/travel-fee.policy';

import {
  calculateCommission,
  DEFAULT_COMMISSION_RATE_BPS,
} from '../domain/commission.policy';

export { DEFAULT_COMMISSION_RATE_BPS };
const addressSelect = {
  id: true,
  latitude: true,
  longitude: true,
  label: true,
  addressLine: true,
  provinceName: true,
  districtName: true,
  wardName: true,
  streetLine: true,
  contactName: true,
  contactPhone: true,
  note: true,
} satisfies Prisma.CustomerAddressSelect;
type AddressSnapshot = Prisma.CustomerAddressGetPayload<{
  select: typeof addressSelect;
}>;

export interface OrderOriginSnapshot {
  providerId: string;
  latitude: number;
  longitude: number;
  observedAt: number;
}

@Injectable()
export class OrderEligibilityService {
  private readonly minimumReceivingBalance: number;

  constructor(
    private readonly prisma: PrismaService,
    @Inject(PROVIDER_LOCATION_STORE)
    private readonly locations: ProviderLocationStore,
    private readonly calendar: BookingCalendarService,
    private readonly config: ConfigService,
  ) {
    this.minimumReceivingBalance = this.config.get<number>(
      'provider.minReceivingBalanceAmount',
      50_000,
    );
  }

  canReceiveNewOrder(
    wallet: { balanceAmount: number; heldAmount: number } | null,
    commissionAmount: number,
  ): boolean {
    return hasReceivingBalance(
      wallet,
      commissionAmount,
      this.minimumReceivingBalance,
    );
  }

  async load(
    customerId: string,
    dto: Pick<
      OrderQuoteDto,
      'providerServiceId' | 'customerAddressId' | 'inlineAddress'
    >,
    tx: Prisma.TransactionClient = this.prisma,
    snapshotAddress?: AddressSnapshot,
    allowInactive = false,
  ) {
    if (
      !snapshotAddress &&
      Boolean(dto.customerAddressId) === Boolean(dto.inlineAddress)
    )
      throw new BadRequestException(
        'Chọn một địa chỉ đã lưu hoặc nhập địa chỉ mới.',
      );
    const addressPromise =
      snapshotAddress ??
      (dto.inlineAddress
        ? {
            id: '',
            label: dto.inlineAddress.label,
            addressLine: dto.inlineAddress.addressLine,
            provinceName: dto.inlineAddress.provinceName ?? null,
            districtName: dto.inlineAddress.districtName ?? null,
            wardName: dto.inlineAddress.wardName ?? null,
            streetLine: dto.inlineAddress.streetLine ?? null,
            latitude: dto.inlineAddress.latitude,
            longitude: dto.inlineAddress.longitude,
            contactName: null,
            contactPhone: null,
            note: dto.inlineAddress.note ?? null,
          }
        : tx.customerAddress.findFirst({
            where: { id: dto.customerAddressId, userId: customerId },
            select: addressSelect,
          }));
    const providerServicePromise = tx.providerService.findFirst({
      where: {
        id: dto.providerServiceId,
        status: allowInactive ? { in: ['ACTIVE', 'INACTIVE'] } : 'ACTIVE',
        provider: {
          status: 'ACTIVE',
          setupCompletedAt: { not: null },
          user: { status: 'ACTIVE' },
          orders: { none: { status: 'SAFETY_HOLD' } },
        },
        service: { status: 'ACTIVE', category: { status: 'ACTIVE' } },
      },
      select: {
        id: true,
        providerId: true,
        serviceId: true,
        priceAmount: true,
        durationMinutes: true,
        service: {
          select: {
            id: true,
            iconUrl: true,
            coverImageUrl: true,
            category: { select: { code: true, iconUrl: true } },
            name: true,
            currencyCode: true,
            minPriceAmount: true,
            defaultDurationMinutes: true,
          },
        },
        provider: {
          select: {
            id: true,
            userId: true,
            providerType: true,
            displayName: true,
            avatarUrl: true,
            serviceRadiusKm: true,
            serviceAreaLatitude: true,
            serviceAreaLongitude: true,
            workingHours: true,
            wallet: { select: { balanceAmount: true, heldAmount: true } },
          },
        },
      },
    });
    // Quote/availability reads use separate pooled connections; booking writes
    // still recheck both values inside the transaction after taking locks.
    const [address, providerService] = await Promise.all([
      addressPromise,
      providerServicePromise,
    ]);
    if (!address)
      throw new NotFoundException('Không tìm thấy địa chỉ của khách hàng.');
    if (!providerService)
      throw new NotFoundException(
        'Không tìm thấy dịch vụ đang hoạt động của nhà cung cấp.',
      );
    if (providerService.provider.userId === customerId)
      throw new BadRequestException('Không thể tự đặt dịch vụ của mình.');
    const durationMinutes =
      providerService.durationMinutes ??
      providerService.service.defaultDurationMinutes ??
      60;
    const commissionAmount = calculateCommission(providerService.priceAmount);
    return { address, providerService, durationMinutes, commissionAmount };
  }

  async prepare(
    customerId: string,
    dto: OrderQuoteDto,
    tx: Prisma.TransactionClient = this.prisma,
    excludeOrderId?: string,
    snapshot?: {
      durationMinutes: number;
      commissionAmount: number;
      address: AddressSnapshot;
    },
    commissionAmountOverride?: number,
    originSnapshot?: OrderOriginSnapshot,
  ) {
    const loaded = await this.load(
      customerId,
      dto,
      tx,
      snapshot?.address,
      Boolean(excludeOrderId && snapshot),
    );
    const { providerService } = loaded;
    const address = snapshot
      ? { ...loaded.address, ...snapshot.address }
      : loaded.address;
    const durationMinutes = snapshot?.durationMinutes ?? loaded.durationMinutes;
    const commissionAmount =
      snapshot?.commissionAmount ??
      commissionAmountOverride ??
      loaded.commissionAmount;
    const now = new Date();
    const provider = providerService.provider;
    // Already-created appointments are not subject to the original advance-booking lead time.
    let serviceTime =
      excludeOrderId && dto.scheduledAt
        ? new Date(dto.scheduledAt)
        : resolveOrderTime(dto.bookingType, dto.scheduledAt, now);
    const { distanceKm, origin } = await this.travel(
      provider,
      address,
      dto.bookingType,
      originSnapshot,
      tx !== this.prisma ? tx : undefined,
    );
    if (dto.bookingType === BookingType.ASAP) {
      serviceTime = new Date(
        now.getTime() +
          (ASAP_RESPONSE_MINUTES +
            travelMinutes(distanceKm) +
            PREPARATION_MINUTES) *
            MINUTE,
      );
    }
    const blocks =
      (
        await this.calendar.read(
          [provider.id],
          dto.bookingType === BookingType.ASAP ? now : serviceTime,
          new Date(serviceTime.getTime() + 7 * DAY),
          now,
          tx,
          excludeOrderId,
        )
      ).get(provider.id) ?? [];
    const assessment = assessSlot({
      startAt: serviceTime,
      durationMinutes,
      point: address,
      hours: provider.workingHours,
      blocks,
      reservationStartAt:
        dto.bookingType === BookingType.ASAP ? now : undefined,
    });
    const busyNow =
      dto.bookingType === BookingType.ASAP &&
      blocks.some((block) => block.executing);
    const canReceiveNewOrder = this.canReceiveNewOrder(
      provider.wallet,
      commissionAmount,
    );
    const available = assessment.available && !busyNow && canReceiveNewOrder;
    const reason = busyNow
      ? 'PROVIDER_BUSY'
      : !canReceiveNewOrder
        ? 'PROVIDER_NOT_ACCEPTING_ORDERS'
        : assessment.reason;
    const suggestions = available
      ? []
      : suggestSlots({
          startAt: new Date(
            Math.max(
              serviceTime.getTime(),
              now.getTime() + SCHEDULE_LEAD_MINUTES * MINUTE,
            ),
          ),
          until: new Date(
            Math.min(now.getTime() + 30 * DAY, serviceTime.getTime() + 7 * DAY),
          ),
          durationMinutes,
          point: address,
          hours: provider.workingHours,
          blocks,
          limit: 3,
        });
    const travelDistanceKm = estimateTravelDistanceKm(distanceKm);
    const travelFeeAmount = calculateTravelFee(travelDistanceKm);
    return {
      address,
      providerService,
      serviceTime,
      durationMinutes,
      commissionAmount,
      reservedStartAt: dto.bookingType === BookingType.ASAP ? now : serviceTime,
      expectedEndAt: new Date(serviceTime.getTime() + durationMinutes * MINUTE),
      distanceKm: Math.round(distanceKm * 10) / 10,
      travelOrigin: origin,
      servicePriceAmount: providerService.priceAmount,
      travelDistanceKm,
      distanceSource: 'CONSERVATIVE_DISTANCE' as const,
      travelFeeAmount,
      totalAmount: providerService.priceAmount + travelFeeAmount,
      commissionRateBps: DEFAULT_COMMISSION_RATE_BPS,
      available,
      reason,
      suggestedSlots: canReceiveNewOrder ? suggestions : [],
      estimateSource: 'CONSERVATIVE_DISTANCE' as const,
    };
  }

  assertAvailable(
    prepared: Awaited<ReturnType<OrderEligibilityService['prepare']>>,
  ) {
    if (!prepared.available)
      throw new ConflictException({
        code: prepared.reason,
        message:
          'Thợ chưa thể nhận đơn vào thời gian này. Vui lòng chọn giờ khác.',
        suggestedSlots: prepared.suggestedSlots,
      });
  }

  async assertOnline(providerId: string) {
    if (!(await this.locations.getPosition(providerId)))
      throw new ConflictException({
        code: 'PROVIDER_OFFLINE',
        message: 'Hãy bật hoạt động và cập nhật vị trí trước khi khởi hành.',
      });
  }

  async captureOrigin(
    dto: Pick<OrderQuoteDto, 'providerServiceId' | 'bookingType'>,
    knownProviderId?: string,
  ): Promise<OrderOriginSnapshot | undefined> {
    if (dto.bookingType !== 'ASAP') return undefined;
    const providerId =
      knownProviderId ??
      (
        await this.prisma.providerService.findUnique({
          where: { id: dto.providerServiceId },
          select: { providerId: true },
        })
      )?.providerId;
    if (!providerId)
      throw new NotFoundException('Không tìm thấy dịch vụ của thợ.');
    const point = await this.locations.getPosition(providerId);
    if (!point)
      throw new ConflictException({
        code: 'PROVIDER_OFFLINE',
        message: 'Thợ chưa bật hoạt động hoặc GPS đã hết hạn.',
      });
    return {
      ...point,
      providerId,
      observedAt: Date.now(),
    };
  }

  async distance(
    provider: {
      id: string;
      serviceRadiusKm: number | null;
      serviceAreaLatitude: number | null;
      serviceAreaLongitude: number | null;
    },
    address: { latitude: number; longitude: number },
    type: BookingType,
  ) {
    return (await this.travel(provider, address, type)).distanceKm;
  }

  private async travel(
    provider: {
      id: string;
      serviceRadiusKm: number | null;
      serviceAreaLatitude: number | null;
      serviceAreaLongitude: number | null;
    },
    address: { latitude: number; longitude: number },
    type: BookingType,
    snapshot?: OrderOriginSnapshot,
    transaction?: Prisma.TransactionClient,
  ) {
    if (provider.serviceRadiusKm === null)
      throw new BadRequestException('Thợ chưa cấu hình bán kính nhận đơn.');
    if (type === 'ASAP' && transaction && !snapshot)
      throw new ConflictException('Cần lấy vị trí trước khi khóa lịch.');
    if (
      snapshot &&
      (snapshot.providerId !== provider.id ||
        snapshot.observedAt < Date.now() - 30_000)
    )
      throw new ConflictException('Vị trí không còn hợp lệ. Vui lòng lấy báo giá mới.');
    const origin =
      type === BookingType.ASAP
        ? (snapshot ?? (await this.locations.getPosition(provider.id)))
        : provider.serviceAreaLatitude !== null &&
            provider.serviceAreaLongitude !== null
          ? {
              latitude: provider.serviceAreaLatitude,
              longitude: provider.serviceAreaLongitude,
            }
          : null;
    if (!origin)
      throw new ConflictException({
        code:
          type === BookingType.ASAP
            ? 'PROVIDER_OFFLINE'
            : 'SERVICE_AREA_NOT_CONFIGURED',
        message: 'Thợ chưa sẵn sàng nhận đơn theo hình thức này.',
      });
    const distance = calculateDistanceKm(origin, address);
    if (distance > provider.serviceRadiusKm)
      throw new ConflictException({
        code: 'OUTSIDE_PROVIDER_RADIUS',
        message: 'Địa chỉ nằm ngoài bán kính nhận đơn do thợ cấu hình.',
      });
    return {
      distanceKm: distance,
      origin: { latitude: origin.latitude, longitude: origin.longitude },
    };
  }
}
