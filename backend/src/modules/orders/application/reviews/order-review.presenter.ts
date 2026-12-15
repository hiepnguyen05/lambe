import type { Prisma } from '@prisma/client';

export const publicReviewSelect = {
  id: true,
  rating: true,
  comment: true,
  createdAt: true,
} satisfies Prisma.OrderReviewSelect;

type PublicReview = Prisma.OrderReviewGetPayload<{
  select: typeof publicReviewSelect;
}>;

export function presentReview(review: PublicReview) {
  return {
    id: review.id,
    rating: review.rating,
    comment: review.comment,
    createdAt: review.createdAt,
  };
}

export interface ReviewSummary {
  count: number;
  averageRating: number | null;
}
