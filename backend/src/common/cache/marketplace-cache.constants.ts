export const MARKETPLACE_CACHE_KEYS = {
  activeCategories: 'service-categories:active:v1',
  activeServices: 'services:active:v2',
} as const;

export const SERVICE_REVIEW_SUMMARY_CACHE_PREFIX =
  'lambe:catalog:service-review-summary:v1:';

export const serviceReviewSummaryCacheKey = (serviceId: string) =>
  `${SERVICE_REVIEW_SUMMARY_CACHE_PREFIX}${serviceId}`;
