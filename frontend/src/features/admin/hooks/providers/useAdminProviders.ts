import { useCallback, useState } from 'react';
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import { apiRequest } from '../../../../lib/api-client';
import { useAdminAuth } from '../auth/useAdminAuth';
import { useDebounce } from '../useDebounce';

export type ProviderType = 'INDIVIDUAL' | 'ORGANIZATION';
export type ProviderProfileStatus = 'SETUP_REQUIRED' | 'ACTIVE' | 'SUSPENDED';
export type ProviderStatusAction = 'ACTIVE' | 'SUSPENDED';

export interface AdminProvider {
  id: string;
  providerType: ProviderType;
  displayName: string;
  avatarUrl: string | null;
  experienceYears: number | null;
  status: ProviderProfileStatus;
  serviceAreaName: string | null;
  serviceRadiusKm: number | null;
  setupCompletedAt: string | null;
  createdAt: string;
  updatedAt: string;
  user: {
    id: string;
    fullName: string | null;
    phone: string;
    avatarUrl: string | null;
    status: 'ACTIVE' | 'INACTIVE' | 'BLOCKED';
  };
  serviceCounts: {
    total: number;
    active: number;
    suspended: number;
  };
  isOnline: boolean;
  lastHeartbeatAt: string | null;
}

export interface AdminProviderDetail extends Omit<AdminProvider, 'serviceCounts'> {
  biography: string | null;
  serviceAreaLatitude: number | null;
  serviceAreaLongitude: number | null;
  sourceApplicationId: string;
  wallet: {
    balanceAmount: number;
    heldAmount: number;
    currencyCode: string;
    updatedAt: string;
  } | null;
  workingHours: Array<{
    dayOfWeek: number;
    startMinute: number;
    endMinute: number;
  }>;
  services: Array<{
    id: string;
    priceAmount: number;
    durationMinutes: number | null;
    description: string | null;
    status: 'INACTIVE' | 'ACTIVE' | 'SUSPENDED';
    service: {
      id: string;
      code: string;
      name: string;
      category: { id: string; name: string };
    };
  }>;
}

export interface ProviderSummary {
  total: number;
  setupRequired: number;
  active: number;
  suspended: number;
  individuals: number;
  organizations: number;
}

interface ProviderListResponse {
  data: AdminProvider[];
  meta: {
    page: number;
    limit: number;
    total: number;
    totalPages: number;
    summary: ProviderSummary;
  };
}

const emptySummary: ProviderSummary = {
  total: 0,
  setupRequired: 0,
  active: 0,
  suspended: 0,
  individuals: 0,
  organizations: 0,
};

export function useAdminProviders() {
  const { isAuthenticated } = useAdminAuth();
  const queryClient = useQueryClient();
  const [searchQuery, setSearchQuery] = useState('');
  const debouncedSearch = useDebounce(searchQuery.trim(), 350);
  const [providerType, setProviderType] = useState<'ALL' | ProviderType>('ALL');
  const [status, setStatus] = useState<'ALL' | ProviderProfileStatus>('ALL');
  const [pageState, setPageState] = useState({ page: 1, limit: 20 });
  const [activeAction, setActiveAction] = useState<string | null>(null);

  const query = useQuery({
    queryKey: ['admin-providers', pageState.page, pageState.limit, debouncedSearch, providerType, status],
    queryFn: async ({ signal }) => {
      const params = new URLSearchParams({
        page: pageState.page.toString(),
        limit: pageState.limit.toString(),
      });
      if (debouncedSearch) params.set('search', debouncedSearch);
      if (providerType !== 'ALL') params.set('providerType', providerType);
      if (status !== 'ALL') params.set('status', status);

      const response = await apiRequest<ProviderListResponse>(
        `/admin/providers?${params.toString()}`,
        { signal },
      );
      if (!Array.isArray(response.data)) {
        throw new Error('Máy chủ trả về danh sách nhà cung cấp không hợp lệ.');
      }
      return response;
    },
    enabled: isAuthenticated,
    placeholderData: keepPreviousData,
  });

  const totalPages = Math.max(query.data?.meta?.totalPages ?? 1, 1);
  const pagination = {
    page: pageState.page,
    limit: pageState.limit,
    totalPages,
  };

  const setPagination = useCallback(
    (
      updater:
        | { page: number; limit: number; totalPages: number }
        | ((prev: { page: number; limit: number; totalPages: number }) => {
            page: number;
            limit: number;
            totalPages: number;
          }),
    ) => {
      setPageState((current) => {
        const next =
          typeof updater === 'function'
            ? updater({ ...current, totalPages })
            : updater;
        return { page: next.page, limit: next.limit };
      });
    },
    [totalPages],
  );

  const selectProviderType = (value: 'ALL' | ProviderType) => {
    setProviderType(value);
    setPageState((current) => ({ ...current, page: 1 }));
  };

  const selectStatus = (value: 'ALL' | ProviderProfileStatus) => {
    setStatus(value);
    setPageState((current) => ({ ...current, page: 1 }));
  };

  const changeSearch = (value: string) => {
    setSearchQuery(value);
    setPageState((current) => ({ ...current, page: 1 }));
  };

  const invalidateProviders = useCallback(
    () => queryClient.invalidateQueries({ queryKey: ['admin-providers'] }),
    [queryClient],
  );

  const fetchProviderDetail = async (providerId: string, signal?: AbortSignal) => {
    if (!isAuthenticated) throw new Error('Phiên đăng nhập không hợp lệ.');
    const response = await apiRequest<{ data: AdminProviderDetail }>(
      `/admin/providers/${providerId}`,
      { signal },
    );
    return response.data;
  };

  const updateProviderStatus = async (
    providerId: string,
    nextStatus: ProviderStatusAction,
    reason: string,
  ) => {
    if (!isAuthenticated) throw new Error('Phiên đăng nhập không hợp lệ.');
    setActiveAction(`${nextStatus}:${providerId}`);
    try {
      const response = await apiRequest<{ data: AdminProviderDetail }>(
        `/admin/providers/${providerId}/status`,
        {
          method: 'PATCH',
          body: JSON.stringify({ status: nextStatus, reason }),
        },
      );
      await invalidateProviders();
      return response.data;
    } finally {
      setActiveAction(null);
    }
  };

  const updateProviderAccountStatus = async (
    userId: string,
    nextStatus: 'ACTIVE' | 'BLOCKED',
    reason: string,
  ) => {
    if (!isAuthenticated) throw new Error('Phiên đăng nhập không hợp lệ.');
    setActiveAction(`account:${userId}`);
    try {
      await apiRequest(`/admin/customers/${userId}/status`, {
        method: 'PATCH',
        body: JSON.stringify({ status: nextStatus, reason }),
      });
      await invalidateProviders();
      return nextStatus;
    } finally {
      setActiveAction(null);
    }
  };

  const syncProviderAvatar = async (providerId: string) => {
    if (!isAuthenticated) throw new Error('Phiên đăng nhập không hợp lệ.');
    setActiveAction(`avatar:${providerId}`);
    try {
      const response = await apiRequest<{ data: AdminProviderDetail }>(
        `/admin/providers/${providerId}/avatar/sync`,
        { method: 'POST' },
      );
      await invalidateProviders();
      return response.data;
    } finally {
      setActiveAction(null);
    }
  };

  const updateProviderServiceStatus = async (
    providerId: string,
    serviceId: string,
    action: 'suspend' | 'restore',
    reason?: string,
  ) => {
    if (!isAuthenticated) throw new Error('Phiên đăng nhập không hợp lệ.');
    setActiveAction(`service:${serviceId}`);
    try {
      await apiRequest(`/admin/providers/${providerId}/services/${serviceId}/${action}`, {
        method: 'POST',
        body: action === 'suspend' ? JSON.stringify({ reason }) : undefined,
      });
      await invalidateProviders();
      return fetchProviderDetail(providerId);
    } finally {
      setActiveAction(null);
    }
  };

  return {
    providers: query.data?.data ?? [],
    summary: query.data?.meta?.summary ?? emptySummary,
    searchQuery,
    changeSearch,
    providerType,
    selectProviderType,
    status,
    selectStatus,
    pagination,
    setPagination,
    isLoading: query.isLoading || query.isFetching,
    activeAction,
    error: query.error
      ? toMessage(query.error, 'Không thể tải danh sách chuyên viên và đối tác.')
      : null,
    refetch: async () => {
      await query.refetch();
    },
    fetchProviderDetail,
    updateProviderStatus,
    updateProviderAccountStatus,
    syncProviderAvatar,
    updateProviderServiceStatus,
  };
}

function toMessage(error: unknown, fallback: string) {
  return error instanceof Error ? error.message : fallback;
}
