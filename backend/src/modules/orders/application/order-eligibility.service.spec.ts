import { ConflictException, NotFoundException } from '@nestjs/common';
import { OrderEligibilityService } from './order-eligibility.service';

describe('booking eligibility', () => {
  const point = { latitude: 21.028, longitude: 105.834 };
  function context() {
    const provider = {
      id: 'provider',
      userId: 'provider-user',
      serviceRadiusKm: 5,
      serviceAreaLatitude: point.latitude,
      serviceAreaLongitude: point.longitude,
      wallet: { balanceAmount: 100000, heldAmount: 0 },
      workingHours: Array.from({ length: 7 }, (_, dayOfWeek) => ({
        dayOfWeek,
        startMinute: 0,
        endMinute: 1440,
      })),
    };
    const prisma = {
      customerAddress: {
        findFirst: jest.fn().mockResolvedValue({ id: 'address', ...point }),
      },
      providerService: {
        findMany: jest.fn(),
        findFirst: jest.fn().mockResolvedValue({
          id: 'service',
          providerId: provider.id,
          provider,
          priceAmount: 100000,
          durationMinutes: 60,
          service: { name: 'Haircut', currencyCode: 'VND' },
        }),
      },
    };
    const locations = { getPosition: jest.fn().mockResolvedValue(point) };
    const calendar = { read: jest.fn().mockResolvedValue(new Map()) };
    return {
      service: new OrderEligibilityService(
        prisma as never,
        locations as never,
        calendar as never,
        {
          get: jest
            .fn()
            .mockImplementation((key: string, fallback: number) =>
              key === 'provider.minReceivingBalanceAmount' ? 50_000 : fallback,
            ),
        } as never,
      ),
      provider,
      prisma,
      locations,
      calendar,
    };
  }
  beforeEach(() =>
    jest.useFakeTimers().setSystemTime(new Date('2026-10-12T03:00:00Z')),
  );
  afterEach(() => jest.useRealTimers());
  const dto = {
    providerServiceId: 'service',
    customerAddressId: 'address',
    bookingType: 'SCHEDULED' as const,
    scheduledAt: '2026-10-12T14:00:00+07:00',
  };

  it('calculates a mixed-category basket from one provider and rejects different providers', async () => {
    const { service, prisma, provider } = context();
    const one = {
      id: 'service',
      providerId: provider.id,
      serviceId: 's1',
      provider,
      priceAmount: 100_000,
      durationMinutes: 30,
      service: {
        name: 'Cắt',
        categoryId: 'hair',
        currencyCode: 'VND',
        minPriceAmount: 80_000,
      },
    };
    const two = {
      ...one,
      id: 'service2',
      serviceId: 's2',
      priceAmount: 150_000,
      durationMinutes: 45,
      service: { ...one.service, name: 'Sơn móng', categoryId: 'nail' },
    };
    prisma.providerService.findMany.mockResolvedValue([one, two]);
    const prepared = await service.prepare('customer', {
      ...dto,
      providerServiceIds: ['service2', 'service'],
    });
    expect(prepared.servicePriceAmount).toBe(250_000);
    expect(prepared.durationMinutes).toBe(75);
    expect(prepared.items).toHaveLength(2);
    expect(
      prepared.expectedEndAt.getTime() - prepared.serviceTime.getTime(),
    ).toBe(75 * 60_000);
    prisma.providerService.findMany.mockResolvedValue([
      one,
      { ...two, providerId: 'other' },
    ]);
    await expect(
      service.prepare('customer', {
        ...dto,
        providerServiceIds: ['service', 'service2'],
      }),
    ).rejects.toThrow();
  });

  it('rechecks live position even when an ASAP position snapshot was captured earlier', async () => {
    const { service, locations, prisma } = context();
    const snapshot = await service.captureOrigin(
      { providerServiceId: 'service', bookingType: 'ASAP' },
      'provider',
    );
    locations.getPosition.mockResolvedValue(null);
    await expect(
      service.prepare(
        'customer',
        { ...dto, bookingType: 'ASAP', scheduledAt: undefined },
        { tx: prisma as never, originSnapshot: snapshot },
      ),
    ).rejects.toMatchObject({ response: { code: 'PROVIDER_OFFLINE' } });
  });

  it('allows a future booking while the provider is offline', async () => {
    const { service, locations } = context();
    locations.getPosition.mockResolvedValue(null);
    expect((await service.prepare('customer', dto)).available).toBe(true);
    expect(locations.getPosition).not.toHaveBeenCalled();
  });
  it('allows an inactive offering only when rechecking an existing order', async () => {
    const { service, prisma } = context();
    await service.prepare('customer', dto, {
      excludeOrderId: 'existing-order',
      snapshot: {
        durationMinutes: 60,
        commissionAmount: 10000,
        address: {
          id: 'address',
          latitude: point.latitude,
          longitude: point.longitude,
          label: 'Nhà',
          addressLine: 'Hà Nội',
        } as never,
      },
    });
    const queries = prisma.providerService.findFirst.mock
      .calls as unknown as Array<[{ where: { status: unknown } }]>;
    expect(queries[0][0].where.status).toEqual({ in: ['ACTIVE', 'INACTIVE'] });
  });
  it('checks the selected provider directly without truncating a nearby list', async () => {
    const { service, locations } = context();
    expect(
      (
        await service.prepare('customer', {
          ...dto,
          bookingType: 'ASAP',
          scheduledAt: undefined,
        })
      ).available,
    ).toBe(true);
    expect(locations.getPosition).toHaveBeenCalledWith('provider');
  });
  it('rejects ASAP when the location heartbeat is missing', async () => {
    const { service, locations } = context();
    locations.getPosition.mockResolvedValue(null);
    await expect(
      service.prepare('customer', {
        ...dto,
        bookingType: 'ASAP',
        scheduledAt: undefined,
      }),
    ).rejects.toBeInstanceOf(ConflictException);
  });
  it('requires a fresh GPS heartbeat before departure even for a scheduled order', async () => {
    const { service, locations } = context();
    locations.getPosition.mockResolvedValue(null);
    await expect(service.assertOnline('provider')).rejects.toBeInstanceOf(
      ConflictException,
    );
    locations.getPosition.mockResolvedValue(point);
    await expect(service.assertOnline('provider')).resolves.toBeUndefined();
  });
  it('enforces the provider radius even if search radius is larger', async () => {
    const { service, provider } = context();
    provider.serviceAreaLatitude += 0.1;
    await expect(service.prepare('customer', dto)).rejects.toBeInstanceOf(
      ConflictException,
    );
  });
  it('cannot use an address belonging to another account', async () => {
    const { service, prisma } = context();
    prisma.customerAddress.findFirst.mockResolvedValue(null);
    await expect(service.prepare('customer', dto)).rejects.toBeInstanceOf(
      NotFoundException,
    );
  });
  it('starts independent address and offering reads together for a booking quote', async () => {
    const { service, prisma } = context();
    let resolveAddress:
      | ((value: { id: string; latitude: number; longitude: number }) => void)
      | undefined;
    prisma.customerAddress.findFirst.mockReturnValue(
      new Promise((resolve) => {
        resolveAddress = resolve;
      }),
    );
    const loading = service.load('customer', dto);
    expect(prisma.providerService.findFirst).toHaveBeenCalledTimes(1);
    resolveAddress?.({ id: 'address', ...point });
    await expect(loading).resolves.toHaveProperty(
      'providerService.id',
      'service',
    );
  });
  it('does not offer appointments when funds are insufficient', async () => {
    const { service, provider } = context();
    provider.wallet.heldAmount = 100000;
    expect(await service.prepare('customer', dto)).toMatchObject({
      available: false,
      reason: 'PROVIDER_NOT_ACCEPTING_ORDERS',
      suggestedSlots: [],
    });
  });
  it('does not offer appointments when available balance is below the 50,000 VND floor', async () => {
    const { service, provider } = context();
    provider.wallet.balanceAmount = 49_999;
    expect(await service.prepare('customer', dto)).toMatchObject({
      available: false,
      reason: 'PROVIDER_NOT_ACCEPTING_ORDERS',
      suggestedSlots: [],
    });
  });
  it('suggests a later slot for a conflicting request without revealing another customer', async () => {
    const { service, calendar } = context();
    calendar.read.mockResolvedValue(
      new Map([
        [
          'provider',
          [
            {
              startAt: new Date(dto.scheduledAt),
              endAt: new Date('2026-10-12T15:00:00+07:00'),
              point,
            },
          ],
        ],
      ]),
    );
    const response = await service.prepare('customer', dto);
    expect(response.available).toBe(false);
    expect(response.suggestedSlots[0].startAt).toEqual(
      new Date('2026-10-12T15:30:00+07:00'),
    );
  });

  it('rejects self-booking when customer is the provider owner', async () => {
    const { service, provider } = context();
    provider.userId = 'customer';

    await expect(service.load('customer', dto)).rejects.toThrow(
      'Không thể tự đặt dịch vụ của mình.',
    );
  });

  it('rejects a stale ASAP originSnapshot older than 30 seconds', async () => {
    const { service } = context();
    const staleOrigin = {
      ...point,
      providerId: 'provider',
      observedAt: Date.now() - 31_000,
    };

    await expect(
      service.prepare(
        'customer',
        {
          providerServiceId: 'service',
          customerAddressId: 'address',
          bookingType: 'ASAP',
        },
        { originSnapshot: staleOrigin },
      ),
    ).rejects.toBeInstanceOf(ConflictException);
  });
});
