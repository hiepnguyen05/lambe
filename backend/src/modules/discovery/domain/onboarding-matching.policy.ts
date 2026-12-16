import { CustomerPricePreference, ServiceTargetAudience } from '@prisma/client';
import type {
  CachedCustomerOnboarding,
  CachedProviderServiceOffering,
} from '../application/discovery-cache.service';

export function hasActiveOnboarding(
  onboarding: CachedCustomerOnboarding | null,
): onboarding is CachedCustomerOnboarding {
  if (!onboarding) return false;
  if (onboarding.onboardingStatus === 'SKIPPED') return false;
  return (
    onboarding.categoryIds.length > 0 ||
    onboarding.serviceIds.length > 0 ||
    onboarding.preferredAudience !== ServiceTargetAudience.ALL ||
    onboarding.pricePreference !== CustomerPricePreference.NO_PREFERENCE
  );
}

export function selectOfferingForOnboarding(
  offerings: CachedProviderServiceOffering[],
  onboarding: CachedCustomerOnboarding | null,
  useOnboarding: boolean,
): {
  offering: CachedProviderServiceOffering;
  matchedOnboarding: boolean;
} {
  const pricePref =
    onboarding?.pricePreference ?? CustomerPricePreference.NO_PREFERENCE;
  if (!useOnboarding || !onboarding) {
    return {
      offering: pickByPricePreference(offerings, pricePref),
      matchedOnboarding: false,
    };
  }

  const serviceSet = new Set(onboarding.serviceIds);
  const categorySet = new Set(onboarding.categoryIds);
  const hasInterestFilter = serviceSet.size > 0 || categorySet.size > 0;

  const matched = offerings.filter((item) => {
    const audienceOk =
      onboarding.preferredAudience === ServiceTargetAudience.ALL ||
      item.service.targetAudience === onboarding.preferredAudience ||
      item.service.targetAudience === ServiceTargetAudience.ALL;
    if (!audienceOk) return false;
    if (!hasInterestFilter) return true;
    return (
      serviceSet.has(item.service.id) ||
      categorySet.has(item.service.categoryId)
    );
  });

  if (matched.length > 0) {
    const sorted = [...matched].sort((a, b) => {
      const aSvc = serviceSet.has(a.service.id) ? 1 : 0;
      const bSvc = serviceSet.has(b.service.id) ? 1 : 0;
      if (bSvc !== aSvc) return bSvc - aSvc;
      return compareByPricePreference(a, b, pricePref);
    });
    return { offering: sorted[0], matchedOnboarding: true };
  }

  return {
    offering: pickByPricePreference(offerings, pricePref),
    matchedOnboarding: false,
  };
}

function pickByPricePreference(
  offerings: CachedProviderServiceOffering[],
  pricePreference: CustomerPricePreference,
): CachedProviderServiceOffering {
  return [...offerings].sort((a, b) =>
    compareByPricePreference(a, b, pricePreference),
  )[0];
}

function compareByPricePreference(
  a: CachedProviderServiceOffering,
  b: CachedProviderServiceOffering,
  pricePreference: CustomerPricePreference,
) {
  if (pricePreference === CustomerPricePreference.PREMIUM) {
    return b.priceAmount - a.priceAmount || a.id.localeCompare(b.id);
  }
  return a.priceAmount - b.priceAmount || a.id.localeCompare(b.id);
}
