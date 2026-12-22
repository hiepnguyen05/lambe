export type WalletTopUpStatus =
  | 'CREATED'
  | 'PENDING_PAYMENT'
  | 'SUCCEEDED'
  | 'FAILED'
  | 'EXPIRED';

export type WalletTransactionType =
  | 'HOLD'
  | 'RELEASE'
  | 'COMMISSION'
  | 'ADJUSTMENT'
  | 'TOP_UP'
  | 'REFUND'
  | 'VOUCHER_REIMBURSEMENT';

export interface AdminPaymentsSummary {
  sepayEnabled: boolean;
  topUps: {
    succeededAmount: number;
    succeededCount: number;
    last30DaysAmount: number;
    last30DaysCount: number;
    pendingAmount: number;
    pendingCount: number;
    reviewRequiredCount: number;
    openIncidentCount?: number;
  };
  wallets: {
    totalCount: number;
    totalBalanceAmount: number;
    totalHeldAmount: number;
    totalAvailableAmount: number;
    lowBalanceCount: number;
  };
  commission: {
    totalAmount: number;
    transactionCount: number;
  };
}

export interface AdminTopUpRow {
  id: string;
  walletId: string;
  amount: number;
  status: WalletTopUpStatus;
  gateway: string;
  orderId: string;
  orderInfo: string;
  externalTransactionId: string | null;
  sepayTransId: string | null;
  momoTransId: string | null;
  resultCode: number | null;
  resultMessage: string | null;
  needsReview: boolean;
  reconcileFailures: number;
  paidAt: string | null;
  expiresAt: string;
  createdAt: string;
  updatedAt: string;
  provider: {
    id: string;
    displayName: string;
    status: string;
    phone: string;
  };
  wallet: {
    id: string;
    balanceAmount: number;
    heldAmount: number;
    availableAmount: number;
  };
}

export interface AdminTopUpDetail extends AdminTopUpRow {
  ledgerIntegrityIssue?: boolean;
  requestId: string;
  nextReconcileAt: string | null;
  wallet: AdminTopUpRow['wallet'] & {
    currencyCode: string;
  };
  ledgerEntry: {
    id: string;
    type: WalletTransactionType;
    amount: number;
    balanceBeforeAmount: number;
    balanceAfterAmount: number;
    reason: string | null;
    createdAt: string;
  } | null;
  paymentEvents: Array<{
    id: string;
    action: string;
    result: string;
    metadata: Record<string, unknown> | null;
    createdAt: string;
  }>;
}

export interface AdminWalletTransactionRow {
  id: string;
  walletId: string;
  orderId: string | null;
  type: WalletTransactionType;
  amount: number;
  balanceBeforeAmount: number;
  balanceAfterAmount: number;
  heldBeforeAmount: number;
  heldAfterAmount: number;
  reason: string | null;
  createdAt: string;
  provider: {
    id: string;
    displayName: string;
    phone: string;
  };
  order: {
    id: string;
    serviceName: string;
    status: string;
  } | null;
}

export interface AdminProviderWalletRow {
  id: string;
  providerId: string;
  balanceAmount: number;
  heldAmount: number;
  availableAmount: number;
  isLowBalance: boolean;
  currencyCode: string;
  updatedAt: string;
  topUpCount: number;
  transactionCount: number;
  provider: {
    id: string;
    displayName: string;
    status: string;
    phone: string;
  };
}

export interface PaginatedMeta {
  page: number;
  limit: number;
  total: number;
  totalPages: number;
}
