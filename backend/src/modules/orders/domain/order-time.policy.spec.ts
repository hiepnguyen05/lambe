import { BadRequestException } from '@nestjs/common';
import { BookingType } from '@prisma/client';
import {
  MAX_SCHEDULE_AHEAD_MS,
  MIN_SCHEDULE_LEAD_MS,
  resolveOrderTime,
  vietnameseDayAndMinute,
} from './order-time.policy';

describe('order-time policy', () => {
  const now = new Date('2026-10-09T08:00:00.000Z');

  it('uses current time for ASAP orders', () => {
    expect(resolveOrderTime(BookingType.ASAP, undefined, now)).toEqual(now);
  });

  it('does not accept scheduledAt for ASAP orders', () => {
    expect(() =>
      resolveOrderTime(BookingType.ASAP, '2026-10-09T11:00:00.000Z', now),
    ).toThrow(BadRequestException);
  });

  it('requires scheduled orders to be between 60 minutes and 30 days ahead', () => {
    expect(() =>
      resolveOrderTime(
        BookingType.SCHEDULED,
        new Date(now.getTime() + MIN_SCHEDULE_LEAD_MS - 1).toISOString(),
        now,
      ),
    ).toThrow(BadRequestException);
    expect(() =>
      resolveOrderTime(
        BookingType.SCHEDULED,
        new Date(now.getTime() + MAX_SCHEDULE_AHEAD_MS + 1).toISOString(),
        now,
      ),
    ).toThrow(BadRequestException);
  });

  it('interprets working hours in Vietnam time', () => {
    const serviceTime = new Date('2026-10-09T11:00:00.000Z');
    expect(vietnameseDayAndMinute(serviceTime)).toEqual({
      dayOfWeek: 5,
      minuteOfDay: 18 * 60,
    });
  });
});
