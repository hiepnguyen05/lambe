import { useState, useCallback } from 'react';
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import { apiRequest } from '../../../../lib/api-client';
import { useAdminAuth } from '../auth/useAdminAuth';
import { useDebounce } from '../useDebounce';

export interface AdminCustomer {
  id: string;
  phone: string;
  fullName: string | null;
  avatarUrl: string | null;
  status: 'ACTIVE' | 'INACTIVE' | 'BLOCKED';
  roles: string[];
  customerProfile: {
    gender: 'MALE' | 'FEMALE' | 'OTHER' | null;
    onboardingStatus: string | null;
  } | null;
  createdAt: string;
}

export interface CustomerSummary {
  total: number;
  active: number;
  blocked: number;
  inactive: number;
}

interface CustomersListResponse {
  data: AdminCustomer[];
  meta: {
    total: number;
    summary?: CustomerSummary;
  };
}

export function useCustomers() {
  const [searchQuery, setSearchQuery] = useState('');
  const debouncedSearch = useDebounce(searchQuery.trim(), 350);
  const [statusFilter, setStatusFilter] = useState('all');
  const [genderFilter, setGenderFilter] = useState('all');
  const [onboardingFilter, setOnboardingFilter] = useState('all');
  const [providerStatusFilter, setProviderStatusFilter] = useState('all');
  const [createdFrom, setCreatedFrom] = useState('');
  const [createdTo, setCreatedTo] = useState('');
  const [selectedRowIds, setSelectedRowIds] = useState<string[]>([]);
  const [pagination, setPagination] = useState({ page: 1, limit: 10 });

  const { isAuthenticated } = useAdminAuth();
  const queryClient = useQueryClient();

  const resetPage = useCallback(() => {
    setPagination((prev) => (prev.page === 1 ? prev : { ...prev, page: 1 }));
  }, []);

  const changeSearch = useCallback(
    (val: string) => {
      setSearchQuery(val);
      resetPage();
    },
    [resetPage],
  );

  const changeStatus = useCallback(
    (val: string) => {
      setStatusFilter(val);
      resetPage();
    },
    [resetPage],
  );

  const changeGender = useCallback(
    (val: string) => {
      setGenderFilter(val);
      resetPage();
    },
    [resetPage],
  );

  const changeOnboarding = useCallback(
    (val: string) => {
      setOnboardingFilter(val);
      resetPage();
    },
    [resetPage],
  );

  const changeProviderStatus = useCallback(
    (val: string) => {
      setProviderStatusFilter(val);
      resetPage();
    },
    [resetPage],
  );

  const changeCreatedFrom = useCallback(
    (val: string) => {
      setCreatedFrom(val);
      resetPage();
    },
    [resetPage],
  );

  const changeCreatedTo = useCallback(
    (val: string) => {
      setCreatedTo(val);
      resetPage();
    },
    [resetPage],
  );

  const query = useQuery({
    queryKey: [
      'admin-customers',
      pagination.page,
      pagination.limit,
      debouncedSearch,
      statusFilter,
      genderFilter,
      onboardingFilter,
      providerStatusFilter,
      createdFrom,
      createdTo,
    ],
    queryFn: async ({ signal }) => {
      const params = new URLSearchParams({
        page: pagination.page.toString(),
        limit: pagination.limit.toString(),
      });
      if (debouncedSearch) params.append('search', debouncedSearch);
      if (statusFilter !== 'all') params.append('status', statusFilter);
      if (genderFilter !== 'all') params.append('gender', genderFilter);
      if (onboardingFilter !== 'all') params.append('onboardingStatus', onboardingFilter);
      if (providerStatusFilter !== 'all') params.append('providerStatus', providerStatusFilter);
      if (createdFrom) params.append('createdFrom', new Date(`${createdFrom}T00:00:00`).toISOString());
      if (createdTo) params.append('createdTo', new Date(`${createdTo}T23:59:59.999`).toISOString());

      return apiRequest<CustomersListResponse>(`/admin/customers?${params.toString()}`, { signal });
    },
    enabled: isAuthenticated,
    placeholderData: keepPreviousData,
  });

  const customers = query.data?.data ?? [];

  const updateCustomerStatus = async (
    id: string,
    status: 'ACTIVE' | 'INACTIVE' | 'BLOCKED',
    reason?: string,
  ) => {
    try {
      const payload: { status: 'ACTIVE' | 'INACTIVE' | 'BLOCKED'; reason?: string } = { status };
      if (status === 'BLOCKED' || status === 'INACTIVE') {
        payload.reason = reason || 'Quản trị viên đã khóa tài khoản này do vi phạm chính sách';
      }
      if (status === 'ACTIVE') {
        payload.reason = 'Quản trị viên mở khóa tài khoản';
      }

      await apiRequest(`/admin/customers/${id}/status`, {
        method: 'PATCH',
        body: JSON.stringify(payload),
      });
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: ['admin-customers'] }),
        queryClient.invalidateQueries({ queryKey: ['admin-customer-summary'] }),
      ]);
      return true;
    } catch (err: unknown) {
      throw new Error(err instanceof Error ? err.message : 'Lỗi khi cập nhật trạng thái');
    }
  };

  const handleSelectAll = (checked: boolean) => {
    if (checked) {
      setSelectedRowIds(customers.map((c) => c.id));
    } else {
      setSelectedRowIds([]);
    }
  };

  const handleSelectRow = (id: string) => {
    setSelectedRowIds((prev) =>
      prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id],
    );
  };

  return {
    customers,
    summary: query.data?.meta?.summary ?? null,
    totalCount: query.data?.meta?.total ?? 0,
    searchQuery,
    setSearchQuery: changeSearch,
    statusFilter,
    setStatusFilter: changeStatus,
    genderFilter,
    setGenderFilter: changeGender,
    onboardingFilter,
    setOnboardingFilter: changeOnboarding,
    providerStatusFilter,
    setProviderStatusFilter: changeProviderStatus,
    createdFrom,
    setCreatedFrom: changeCreatedFrom,
    createdTo,
    setCreatedTo: changeCreatedTo,
    selectedRowIds,
    setSelectedRowIds,
    pagination,
    setPagination,
    isLoading: query.isLoading || query.isFetching,
    error: query.error
      ? query.error instanceof Error
        ? query.error.message
        : 'Lỗi khi tải danh sách khách hàng'
      : null,
    refetch: async () => {
      await query.refetch();
    },
    handleSelectAll,
    handleSelectRow,
    updateCustomerStatus,
  };
}
