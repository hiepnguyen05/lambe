import { INestApplication, ValidationPipe } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { JwtModule, JwtService } from '@nestjs/jwt';
import { createHash, randomUUID } from 'node:crypto';
import request from 'supertest';
import type { App } from 'supertest/types';
import { PrismaService } from '../../src/infrastructure/persistence/postgres/prisma.service';
import { requireIsolatedTestDatabase } from './isolated-test-database';
import { AuditService } from '../../src/infrastructure/audit/audit.service';
import { PROVIDER_LOCATION_STORE } from '../../src/infrastructure/location/provider-location.store';
import { JwtAuthGuard } from '../../src/modules/auth/guards/jwt-auth.guard';
import { OrderQueryService } from '../../src/modules/orders/application/order-query.service';
import { OrdersService } from '../../src/modules/orders/application/orders.service';
import { OrderEligibilityService } from '../../src/modules/orders/application/order-eligibility.service';
import { OrderBookingService } from '../../src/modules/orders/application/booking/order-booking.service';
import { OsrmRoutingService } from '../../src/modules/orders/application/tracking/osrm-routing.service';
import { VoucherService } from '../../src/modules/orders/application/pricing/voucher.service';
import { OrderWalletService } from '../../src/modules/orders/application/payments/order-wallet.service';
import { OrderPaymentDisputeService } from '../../src/modules/orders/application/payments/order-payment-dispute.service';
import { BookingCalendarService } from '../../src/modules/orders/application/scheduling/booking-calendar.service';
import { BookingAvailabilityService } from '../../src/modules/orders/application/scheduling/booking-availability.service';
import { OrderRescheduleService } from '../../src/modules/orders/application/scheduling/order-reschedule.service';
import { CustomerOrdersController } from '../../src/modules/orders/controllers/booking/customer-orders.controller';
import { ProviderOrdersController } from '../../src/modules/orders/controllers/booking/provider-orders.controller';
import { ProviderOrderLifecycleController } from '../../src/modules/orders/controllers/lifecycle/provider-order-lifecycle.controller';
import { BookingCalendarController } from '../../src/modules/orders/controllers/booking/booking-calendar.controller';
import { ProviderDiscoveryService } from '../../src/modules/discovery/application/provider-discovery.service';
import { ScheduledProviderCandidatesService } from '../../src/modules/discovery/application/scheduled-provider-candidates.service';
import { MaintenanceService } from '../../src/infrastructure/maintenance/maintenance.service';
import { ConfigService } from '@nestjs/config';
import { OrderCancellationService } from '../../src/modules/orders/application/cancellation/order-cancellation.service';
import { OrderReviewService } from '../../src/modules/orders/application/reviews/order-review.service';
import { OrderEvidenceService } from '../../src/modules/orders/application/evidence/order-evidence.service';
import { OrderNotificationsService } from '../../src/modules/orders/application/notifications/order-notifications.service';
import { RedisCacheService } from '../../src/infrastructure/cache/redis-cache.service';
import { OrderEvidenceController } from '../../src/modules/orders/controllers/lifecycle/order-evidence.controller';
import { OrderNotificationsController } from '../../src/modules/orders/controllers/lifecycle/order-notifications.controller';
import { ProviderReviewsController } from '../../src/modules/orders/controllers/booking/provider-reviews.controller';
import { MEDIA_STORAGE } from '../../src/modules/upload/application/media-storage.port';
import { ChatService } from '../../src/modules/chat/application/chat.service';
import { PushOutboxService } from '../../src/modules/push/application/push-outbox.service';
import { ChatImageService } from '../../src/modules/chat/application/chat-image.service';
import { ChatQueryService } from '../../src/modules/chat/application/chat-query.service';
import { OrderChatService } from '../../src/modules/chat/application/order-chat.service';
import { ChatModerationService } from '../../src/modules/chat/application/chat-moderation.service';
import { ChatController } from '../../src/modules/chat/controllers/chat.controller';
import { OrderAddOnsService } from '../../src/modules/orders/application/add-ons/order-add-ons.service';
import { OrderAddOnsController } from '../../src/modules/orders/controllers/lifecycle/order-add-ons.controller';
import { RematchController } from '../../src/modules/rematch/controllers/rematch.controller';
import { RematchService } from '../../src/modules/rematch/application/rematch.service';
import { ObservabilityMetrics } from '../../src/infrastructure/observability/observability-metrics.service';
import { ProviderServicesController } from '../../src/modules/providers/controllers/provider-services.controller';
import { ProviderSetupController } from '../../src/modules/providers/controllers/provider-setup.controller';
import { ProviderSetupService } from '../../src/modules/providers/application/provider-setup.service';
import { GuidanceController } from '../../src/modules/guidance/guidance.controller';
import { GuidanceService } from '../../src/modules/guidance/guidance.service';
import { ProviderServiceChangesController } from '../../src/modules/providers/controllers/provider-service-changes.controller';
import { ProviderServicesService } from '../../src/modules/providers/application/services/provider-services.service';
import { ProviderServiceChangesService } from '../../src/modules/providers/application/services/provider-service-changes.service';
import { ProviderServiceChangeDocumentsService } from '../../src/modules/providers/application/services/provider-service-change-documents.service';
import { ProviderServiceChangeNotificationService } from '../../src/modules/providers/application/services/provider-service-change-notification.service';

const bookingControllers = [CustomerOrdersController, ProviderOrdersController];
const bookingSuiteControllers = {
  booking: [
    ...bookingControllers,
    BookingCalendarController,
    RematchController,
  ],
  chat: [CustomerOrdersController, ChatController],
  lifecycle: [
    ...bookingControllers,
    ProviderOrderLifecycleController,
    OrderEvidenceController,
    OrderNotificationsController,
    ProviderReviewsController,
    OrderAddOnsController,
  ],
  provider: [
    ...bookingControllers,
    ProviderServicesController,
    ProviderSetupController,
    GuidanceController,
    ProviderServiceChangesController,
  ],
  reschedule: [...bookingControllers, ProviderOrderLifecycleController],
  rematch: [...bookingControllers, RematchController],
};

export function setupBookingIntegration(
  suite: keyof typeof bookingSuiteControllers,
) {
  let app: INestApplication<App>;

  let prisma: PrismaService;

  let jwt: JwtService;

  const marker = randomUUID();

  const point = { latitude: 21.028, longitude: 105.834 };

  const locations = {
    getPosition: jest.fn().mockResolvedValue(point),
    findNearby: jest.fn().mockResolvedValue([]),
    isOnline: jest.fn().mockResolvedValue(true),
  };

  const scheduledAt = () => {
    const date = new Date(Date.now() + 2 * 86400000);
    date.setUTCHours(7, 0, 0, 0);
    return date.toISOString();
  };

  const scheduledBody = (f: Awaited<ReturnType<typeof fixture>>) => ({
    providerServiceId: f.service.id,
    customerAddressId: f.address.id,
    bookingType: 'SCHEDULED',
    scheduledAt: scheduledAt(),
  });

  beforeAll(async () => {
    requireIsolatedTestDatabase(process.env);
    const url = process.env.TEST_DATABASE_URL;
    prisma = new PrismaService({ datasources: { db: { url } } });
    const module = await Test.createTestingModule({
      imports: [
        JwtModule.register({
          secret: 'booking-integration-only-not-a-real-secret',
        }),
      ],
      controllers: bookingSuiteControllers[suite],
      providers: [
        ObservabilityMetrics,
        OrdersService,
        OrderQueryService,
        ...(suite === 'provider'
          ? [
              ProviderSetupService,
              GuidanceService,
              ProviderServicesService,
              ProviderServiceChangesService,
              ProviderServiceChangeDocumentsService,
              {
                provide: ProviderServiceChangeNotificationService,
                useValue: {
                  enqueue: jest.fn().mockResolvedValue(undefined),
                  enqueueSuspension: jest.fn().mockResolvedValue(undefined),
                },
              },
            ]
          : []),
        OrderEligibilityService,
        OrderBookingService,
        {
          provide: OsrmRoutingService,
          useValue: {
            getRoute: jest.fn().mockResolvedValue(null),
            getDistanceMeters: jest.fn().mockResolvedValue(null),
          },
        },
        VoucherService,
        ChatService,
        OrderChatService,
        {
          provide: PushOutboxService,
          useValue: { enqueue: jest.fn().mockResolvedValue(undefined) },
        },
        ...(suite === 'chat'
          ? [
              { provide: ChatImageService, useValue: { send: jest.fn() } },
              ChatQueryService,
              ChatModerationService,
            ]
          : []),
        OrderWalletService,
        OrderCancellationService,
        OrderReviewService,
        ...(suite === 'reschedule' || suite === 'lifecycle'
          ? [OrderPaymentDisputeService]
          : []),
        ...(suite === 'lifecycle'
          ? [
              OrderEvidenceService,
              OrderNotificationsService,
              OrderAddOnsService,
            ]
          : []),
        {
          provide: RedisCacheService,
          useValue: {
            publishChatUpdate: jest.fn().mockResolvedValue(undefined),
            subscribeOrderNotifications: jest
              .fn()
              .mockResolvedValue(() => Promise.resolve()),
          },
        },
        BookingCalendarService,
        ...(suite === 'booking' ? [BookingAvailabilityService] : []),
        OrderRescheduleService,
        AuditService,
        JwtAuthGuard,
        ...(suite === 'booking' || suite === 'rematch' || suite === 'provider'
          ? [ProviderDiscoveryService, ScheduledProviderCandidatesService]
          : []),
        ...(suite === 'booking' || suite === 'rematch' ? [RematchService] : []),
        MaintenanceService,
        {
          provide: ConfigService,
          useValue: { get: (_: string, fallback: unknown) => fallback },
        },
        { provide: PrismaService, useValue: prisma },
        { provide: PROVIDER_LOCATION_STORE, useValue: locations },
        {
          provide: MEDIA_STORAGE,
          useValue: {
            uploadPrivateImage: jest.fn().mockImplementation(() =>
              Promise.resolve({
                publicId: `test/${randomUUID()}`,
                format: 'png',
                deliveryType: 'authenticated',
              }),
            ),
            createPrivateDownloadUrl: jest
              .fn()
              .mockReturnValue('https://example.test/signed'),
            deleteImage: jest.fn().mockResolvedValue(true),
          },
        },
      ],
    }).compile();
    app = module.createNestApplication<INestApplication<App>>();
    app.setGlobalPrefix('api');
    app.useGlobalPipes(
      new ValidationPipe({
        transform: true,
        whitelist: true,
        forbidNonWhitelisted: true,
      }),
    );
    app.useLogger(['error']);
    await app.init();
    await app.listen(0, '127.0.0.1');
    jwt = app.get(JwtService);
  });

  afterAll(async () => {
    await app?.close();
    await prisma?.$disconnect();
  });

  async function signUserToken(user: { id: string; phone: string }) {
    const sessionId = randomUUID();
    await prisma.userSession.create({
      data: {
        id: sessionId,
        userId: user.id,
        refreshTokenHash: createHash('sha256')
          .update(randomUUID())
          .digest('hex'),
        expiresAt: new Date(Date.now() + 24 * 60 * 60 * 1000),
      },
    });
    return jwt.sign({
      sub: user.id,
      phone: user.phone,
      sessionId,
      purpose: 'access',
    });
  }

  async function fixture() {
    const suffix = randomUUID();
    const code = `TEST_${suffix.replace(/-/g, '').slice(0, 20).toUpperCase()}`;
    const customer = await prisma.user.create({
      data: {
        phone: `customer-${suffix}`,
        fullName: marker,
        roles: { create: { role: 'CUSTOMER' } },
      },
    });
    const owner = await prisma.user.create({
      data: { phone: `provider-${suffix}`, fullName: marker },
    });
    const source = await prisma.providerApplication.create({
      data: {
        userId: owner.id,
        providerType: 'INDIVIDUAL',
        status: 'APPROVED',
      },
    });
    const provider = await prisma.providerProfile.create({
      data: {
        userId: owner.id,
        sourceApplicationId: source.id,
        providerType: 'INDIVIDUAL',
        displayName: marker,
        status: 'ACTIVE',
        setupCompletedAt: new Date(),
        serviceRadiusKm: 5,
        serviceAreaLatitude: point.latitude,
        serviceAreaLongitude: point.longitude,
        workingHours: {
          create: Array.from({ length: 7 }, (_, dayOfWeek) => ({
            dayOfWeek,
            startMinute: 0,
            endMinute: 1440,
          })),
        },
        wallet: { create: { balanceAmount: 1000000 } },
      },
    });
    const category = await prisma.serviceCategory.create({
      data: {
        code,
        name: marker,
        normalizedName: suffix,
        slug: suffix,
        status: 'ACTIVE',
      },
    });
    const catalog = await prisma.service.create({
      data: {
        categoryId: category.id,
        code,
        name: marker,
        normalizedName: suffix,
        slug: suffix,
        status: 'ACTIVE',
        minPriceAmount: 10000,
        maxPriceAmount: 1000000,
        defaultDurationMinutes: 60,
      },
    });
    const service = await prisma.providerService.create({
      data: {
        providerId: provider.id,
        serviceId: catalog.id,
        sourceApplicationId: source.id,
        priceAmount: 100000,
        durationMinutes: 60,
        status: 'ACTIVE',
      },
    });
    const address = await prisma.customerAddress.create({
      data: {
        userId: customer.id,
        label: 'Home',
        addressLine: 'Test address',
        ...point,
        isMapConfirmed: true,
      },
    });
    const token = await signUserToken(customer);
    const providerToken = await signUserToken(owner);
    return {
      customer,
      owner,
      provider,
      service,
      address,
      token,
      providerToken,
    };
  }

  function quote(token: string, body: object) {
    const fields = body as Record<string, unknown>;
    const quoteBody = Object.fromEntries(
      [
        'providerServiceId',
        'providerServiceIds',
        'customerAddressId',
        'inlineAddress',
        'bookingType',
        'scheduledAt',
        'voucherCode',
      ]
        .filter((field) => fields[field] !== undefined)
        .map((field) => [field, fields[field]]),
    );
    return request(app.getHttpServer())
      .post('/api/orders/quote')
      .auth(token, { type: 'bearer' })
      .send(quoteBody);
  }

  async function quoteThenCreate(
    token: string,
    body: object,
    { expectedStatus }: { expectedStatus?: number } = {},
  ) {
    const quoteResponse = await quote(token, body);
    const quoteToken = (
      quoteResponse.body as { data?: { quoteToken?: string } }
    ).data?.quoteToken;
    const response =
      quoteResponse.status === 200
        ? await createWithQuote(token, body, { quoteToken })
        : quoteResponse;
    if (expectedStatus !== undefined)
      expect(response.status).toBe(expectedStatus);
    return response;
  }

  function createWithQuote(
    token: string,
    body: object,
    { quoteToken, key = randomUUID() }: { quoteToken?: string; key?: string },
  ) {
    return request(app.getHttpServer())
      .post('/api/orders')
      .auth(token, { type: 'bearer' })
      .set('Idempotency-Key', key)
      .send({ ...body, quoteToken });
  }

  function action(
    token: string,
    id: string,
    command: string,
    body: object = {},
  ) {
    return request(app.getHttpServer())
      .post(`/api/me/provider/orders/${id}/${command}`)
      .auth(token, { type: 'bearer' })
      .send(body);
  }

  function arrive(
    token: string,
    id: string,
    overrides: Record<string, unknown> = {},
  ) {
    return action(token, id, 'arrive', {
      ...point,
      accuracyMeters: 15,
      capturedAt: new Date().toISOString(),
      ...overrides,
    });
  }

  function uploadEvidence(token: string, orderId: string, type: string) {
    return request(app.getHttpServer())
      .post(`/api/me/provider/orders/${orderId}/evidence/${type}`)
      .auth(token, { type: 'bearer' })
      .query({ latitude: point.latitude, longitude: point.longitude })
      .attach(
        'file',
        Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
        'photo.png',
      );
  }

  return {
    get app() {
      return app;
    },
    get prisma() {
      return prisma;
    },
    marker,
    point,
    locations,
    scheduledAt,
    scheduledBody,
    signUserToken,
    fixture,
    quoteThenCreate,
    createWithQuote,
    quote,
    action,
    arrive,
    uploadEvidence,
  };
}
