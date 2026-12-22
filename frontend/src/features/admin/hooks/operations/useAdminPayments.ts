import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { apiRequest } from '../../../../lib/api-client';
import type {
  AdminPaymentsSummary,
  AdminProviderWalletRow,
  AdminTopUpDetail,
  AdminTopUpRow,
  AdminWalletTransactionRow,
  PaginatedMeta,
  WalletTopUpStatus,
  WalletTransactionType,
} from '../../types/admin-payments.types';

interface ApiItemResponse<T> {
  success: boolean;
  message?: string;
  data: T;
}

interface ApiListResponse<T> {
  success: boolean;
  data: T[];
  meta: PaginatedMeta;
}

function buildQuery(params: Record<string, string | number | boolean | undefined>) {
  const qs = new URLSearchParams();
  for (const [key, value] of Object.entries(params)) {
    if (value !== undefined && value !== '') {
      qs.set(key, String(value));
    }
  }
  const encoded = qs.toString();
  return encoded ? `?${encoded}` : '';
}

export function useAdminPaymentsSummary() {
  return useQuery({
    queryKey: ['admin-payments', 'summary'],
    queryFn: ({ signal }) =>
      apiRequest<ApiItemResponse<AdminPaymentsSummary>>('/admin/payments/summary', {
        signal,
      }),
    staleTime: 20_000,
  });
}

export interface TopUpListParams {
  page: number;
  limit?: number;
  status?: WalletTopUpStatus | '';
  provider?: 'SEPAY' | 'MOMO' | '';
  needsReview?: boolean;
  search?: string;
  from?: string;
  to?: string;
}

export function useAdminTopUps(params: TopUpListParams, enabled = true) {
  return useQuery({
    queryKey: ['admin-payments', 'top-ups', params],
    queryFn: ({ signal }) =>
      apiRequest<ApiListResponse<AdminTopUpRow>>(
        `/admin/payments/top-ups${buildQuery({
          page: params.page,
          limit: params.limit ?? 20,
          status: params.status || undefined,
          provider: params.provider || undefined,
          needsReview: params.needsReview ? 'true' : undefined,
          search: params.search?.trim() || undefined,
          from: params.from || undefined,
          to: params.to || undefined,
        })}`,
        { signal },
      ),
    enabled,
    placeholderData: keepPreviousData,
  });
}

export function useAdminTopUpDetail(id: string | null) {
  return useQuery({
    queryKey: ['admin-payments', 'top-up-detail', id],
    queryFn: ({ signal }) =>
      apiRequest<ApiItemResponse<AdminTopUpDetail>>(`/admin/payments/top-ups/${id}`, {
        signal,
      }),
    enabled: Boolean(id),
  });
}

export interface WalletTransactionListParams {
  page: number;
  limit?: number;
  type?: WalletTransactionType | '';
  walletId?: string;
  search?: string;
  from?: string;
  to?: string;
}

export function useAdminWalletTransactions(
  params: WalletTransactionListParams,
  enabled = true,
) {
  return useQuery({
    queryKey: ['admin-payments', 'transactions', params],
    queryFn: ({ signal }) =>
      apiRequest<ApiListResponse<AdminWalletTransactionRow>>(
        `/admin/payments/transactions${buildQuery({
          page: params.page,
          limit: params.limit ?? 20,
          type: params.type || undefined,
          walletId: params.walletId || undefined,
          search: params.search?.trim() || undefined,
          from: params.from || undefined,
          to: params.to || undefined,
        })}`,
        { signal },
      ),
    enabled,
    placeholderData: keepPreviousData,
  });
}

export interface ProviderWalletListParams {
  page: number;
  limit?: number;
  search?: string;
  lowBalanceOnly?: boolean;
}

export function useAdminProviderWallets(
  params: ProviderWalletListParams,
  enabled = true,
) {
  return useQuery({
    queryKey: ['admin-payments', 'wallets', params],
    queryFn: ({ signal }) =>
      apiRequest<ApiListResponse<AdminProviderWalletRow>>(
        `/admin/payments/wallets${buildQuery({
          page: params.page,
          limit: params.limit ?? 20,
          search: params.search?.trim() || undefined,
          lowBalanceOnly: params.lowBalanceOnly ? 'true' : undefined,
        })}`,
        { signal },
      ),
    enabled,
    placeholderData: keepPreviousData,
  });
}

export function useReconcileTopUpMutation() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (topUpId: string) =>
      apiRequest<ApiItemResponse<AdminTopUpDetail>>(
        `/admin/payments/top-ups/${topUpId}/reconcile`,
        { method: 'POST' },
      ),
    onSuccess: () => {
      void queryClient.invalidateQueries({ queryKey: ['admin-payments'] });
    },
  });
}

export function useAdjustWalletMutation() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (payload: {
      walletId: string;
      amount: number;
      reason: string;
      idempotencyKey?: string;
    }) =>
      apiRequest<ApiItemResponse<unknown>>(
        `/admin/payments/wallets/${payload.walletId}/adjust`,
        {
          method: 'POST',
          body: JSON.stringify({
            amount: payload.amount,
            reason: payload.reason,
            ...(payload.idempotencyKey
              ? { idempotencyKey: payload.idempotencyKey }
              : {}),
          }),
        },
      ),
    onSuccess: () => {
      void queryClient.invalidateQueries({ queryKey: ['admin-payments'] });
    },
  });
}
