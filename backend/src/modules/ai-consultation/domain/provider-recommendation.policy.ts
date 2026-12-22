import { normalizeName } from '../../../common/utils/text-normalizer';

export interface ConsultationProvider {
  id: string;
  available?: boolean;
  displayName?: string;
  avatarUrl?: string | null;
  servicePriceAmount?: number;
  estimatedTravelFeeAmount?: number;
  experienceYears?: number | null;
  distanceKm?: number;
  reviewSummary?: { count: number; averageRating: number | null };
  service?: {
    id?: string;
    priceAmount?: number;
    durationMinutes?: number | null;
    service?: {
      id?: string;
      name?: string;
      slug?: string;
      currencyCode?: string;
      [field: string]: unknown;
    };
  };
  suggestedSlots?: { startAt: Date | string }[];
  fitReason?: string;
}

function finite(value?: number | null): number | undefined {
  return typeof value === 'number' && Number.isFinite(value)
    ? value
    : undefined;
}

/** Discovery owns eligibility and calendar calculations. Do not promote unavailable profiles. */
export function rankConsultationProviders(
  data: readonly ConsultationProvider[],
  preference: string,
  budget?: { min?: number; max?: number },
) {
  const query = normalizeName(preference);
  const budgetFirst = /\b(?:re|tiet kiem|ngan sach|gia thap|chi phi)\b/.test(
    query,
  );
  const experienceFirst =
    /\b(?:kinh nghiem|tay nghe|danh gia|chat luong)\b/.test(query);
  const cheap = (provider: ConsultationProvider) =>
    (finite(provider.servicePriceAmount) ??
      finite(provider.service?.priceAmount) ??
      Infinity) + (finite(provider.estimatedTravelFeeAmount) ?? 0);
  const rating = (provider: ConsultationProvider) => {
    const review = provider.reviewSummary;
    const count = finite(review?.count) ?? 0;
    const average = finite(review?.averageRating);
    return count > 0 && average !== undefined
      ? (average * count + 3.5 * 5) / (count + 5)
      : 0;
  };
  const candidates = data.filter((item) => {
    if (item.available !== true) return false;
    if (budget?.min === undefined && budget?.max === undefined) return true;
    const price = cheap(item);
    return (
      Number.isFinite(price) &&
      (budget.min === undefined || price >= budget.min) &&
      (budget.max === undefined ||
        (finite(item.estimatedTravelFeeAmount) !== undefined &&
          price <= budget.max))
    );
  });
  const ranked = candidates.sort((a, b) => {
    if (budgetFirst && cheap(a) !== cheap(b)) return cheap(a) - cheap(b);
    if (experienceFirst) {
      const difference =
        (finite(b.experienceYears) ?? 0) - (finite(a.experienceYears) ?? 0) ||
        rating(b) - rating(a);
      if (difference) return difference;
    }
    return (
      rating(b) - rating(a) ||
      (finite(a.distanceKm) ?? Infinity) - (finite(b.distanceKm) ?? Infinity) ||
      a.id.localeCompare(b.id)
    );
  });
  return ranked.slice(0, 3).map((item) => {
    const facts: string[] = [
      'Cung cấp dịch vụ bạn đang chọn và phù hợp với khung giờ đã kiểm tra.',
    ];
    const years = finite(item.experienceYears);
    const review = item.reviewSummary;
    const count = finite(review?.count);
    const average = finite(review?.averageRating);
    if (years && years > 0)
      facts.push(`Có ${years} năm kinh nghiệm theo hồ sơ.`);
    if (count && average !== undefined)
      facts.push(
        `Được đánh giá ${average.toFixed(1)}/5 từ ${count} lượt đánh giá.`,
      );
    return { ...item, fitReason: facts.join(' ') };
  });
}

/** Slot hints from discovery are estimates, not reservations. */
export function consultationSlotHints(
  data: readonly ConsultationProvider[],
  now = Date.now(),
): string[] {
  const hints = data.flatMap((provider) => {
    if (provider.available !== false) return [];
    return (provider.suggestedSlots ?? []).flatMap(({ startAt: raw }) => {
      const date =
        raw instanceof Date
          ? raw
          : typeof raw === 'string'
            ? new Date(raw)
            : null;
      return date && Number.isFinite(date.getTime()) && date.getTime() > now
        ? [date.toISOString()]
        : [];
    });
  });
  return [...new Set(hints)].sort().slice(0, 3);
}
