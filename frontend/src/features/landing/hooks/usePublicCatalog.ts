import { useQuery } from '@tanstack/react-query';
import { publicApiGet } from '../../../lib/public-api-client';
import { FALLBACK_CATEGORIES, FALLBACK_SERVICES } from '../data/fallback-catalog';
import type {
  PublicCategory,
  PublicListResponse,
  PublicService,
} from '../types/public-catalog.types';

async function fetchPublicCategories(signal?: AbortSignal): Promise<PublicCategory[]> {
  const response = await publicApiGet<PublicListResponse<PublicCategory>>('/categories', {
    signal,
  });
  return Array.isArray(response?.data) ? response.data : [];
}

async function fetchPublicServices(signal?: AbortSignal): Promise<PublicService[]> {
  const response = await publicApiGet<PublicListResponse<PublicService>>('/services', {
    signal,
  });
  return Array.isArray(response?.data) ? response.data : [];
}

export function usePublicCatalog() {
  const categoriesQuery = useQuery({
    queryKey: ['public', 'categories'],
    queryFn: ({ signal }) => fetchPublicCategories(signal),
    staleTime: 60_000,
    retry: 0,
  });

  const servicesQuery = useQuery({
    queryKey: ['public', 'services'],
    queryFn: ({ signal }) => fetchPublicServices(signal),
    staleTime: 60_000,
    retry: 0,
  });

  const liveCategories =
    Array.isArray(categoriesQuery.data) && categoriesQuery.data.length > 0
      ? categoriesQuery.data
      : null;
  const liveServices =
    Array.isArray(servicesQuery.data) && servicesQuery.data.length > 0
      ? servicesQuery.data
      : null;

  const isUsingFallback =
    !liveServices &&
    (servicesQuery.isError ||
      categoriesQuery.isError ||
      (!servicesQuery.isLoading && !liveServices));

  return {
    categories: liveCategories ?? FALLBACK_CATEGORIES,
    services: liveServices ?? FALLBACK_SERVICES,
    isLoading: categoriesQuery.isLoading || servicesQuery.isLoading,
    isUsingFallback,
    isLiveData: Boolean(liveCategories && liveServices),
  };
}
