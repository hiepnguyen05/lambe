import { BadRequestException } from '@nestjs/common';

export const MAX_BOOKING_SERVICES = 10;

/** The legacy primary identifier is optional when the complete list is supplied. */
export function bookingIds(
  primary?: string,
  ids?: readonly string[],
): string[] {
  const values = ids ?? (primary ? [primary] : []);
  if (
    !values.length ||
    values.length > MAX_BOOKING_SERVICES ||
    values.some((id) => typeof id !== 'string' || !id) ||
    new Set(values).size !== values.length ||
    (primary !== undefined && !values.includes(primary))
  ) {
    throw new BadRequestException('Danh sách dịch vụ không hợp lệ.');
  }
  return [...values].sort();
}

export function sameBookingIds(
  a: readonly string[],
  b: readonly string[],
): boolean {
  const sortedB = [...b].sort();
  return (
    a.length === b.length && [...a].sort().every((id, i) => id === sortedB[i])
  );
}
