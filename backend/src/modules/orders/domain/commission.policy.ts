export const DEFAULT_COMMISSION_RATE_BPS = 1000;

export function calculateCommission(
  amount: number,
  rateBps = DEFAULT_COMMISSION_RATE_BPS,
): number {
  return Math.ceil((amount * rateBps) / 10_000);
}
