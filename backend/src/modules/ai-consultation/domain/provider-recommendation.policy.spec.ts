import { rankConsultationProviders } from './provider-recommendation.policy';

const provider = (id: string, values: Record<string, unknown> = {}) => ({
  id,
  available: true,
  servicePriceAmount: 150000,
  estimatedTravelFeeAmount: 20000,
  ...values,
});

describe('provider consultation ranking', () => {
  it('does not consider busy or unverified profiles bookable', () => {
    expect(
      rankConsultationProviders(
        [provider('busy', { available: false }), { id: 'unknown' }],
        '',
      ),
    ).toEqual([]);
  });
  it('prioritizes verified budget fit including travel and rejects unavailable specialists', () => {
    const candidates = rankConsultationProviders(
      [
        provider('closest', { servicePriceAmount: 190000, distanceKm: 0.5 }),
        provider('busy-cheaper', {
          available: false,
          servicePriceAmount: 50000,
        }),
        provider('budget-fit', { distanceKm: 3, experienceYears: 4 }),
        provider('unknown-fee', { estimatedTravelFeeAmount: undefined }),
      ],
      'Ngân sách tối đa 200k',
      { max: 200000 },
    );
    expect(candidates.map((item) => item.id)).toEqual(['budget-fit']);
    expect(candidates[0].fitReason).toContain('4 năm kinh nghiệm');
  });
  it('uses real experience and reviews when requested, not invented rating', () => {
    const candidates = rankConsultationProviders(
      [
        provider('near', { distanceKm: 1 }),
        provider('experienced', {
          distanceKm: 3,
          experienceYears: 5,
          reviewSummary: { count: 15, averageRating: 4.8 },
        }),
      ],
      'Ưu tiên kinh nghiệm',
    );
    expect(candidates[0].id).toBe('experienced');
    expect(candidates[0].fitReason).toContain('15 lượt đánh giá');
    expect(candidates[1].fitReason).not.toContain('/5');
  });
});
