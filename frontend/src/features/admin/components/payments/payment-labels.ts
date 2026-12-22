import type {
  WalletTopUpStatus,
  WalletTransactionType,
} from '../../types/admin-payments.types';

export const TOP_UP_STATUS_META: Record<
  WalletTopUpStatus,
  { label: string; className: string }
> = {
  CREATED: {
    label: 'Mới tạo',
    className: 'bg-slate-100 text-slate-700 border-slate-200',
  },
  PENDING_PAYMENT: {
    label: 'Chờ thanh toán',
    className: 'bg-amber-50 text-amber-700 border-amber-200',
  },
  SUCCEEDED: {
    label: 'Thành công',
    className: 'bg-emerald-50 text-emerald-700 border-emerald-200',
  },
  FAILED: {
    label: 'Thất bại',
    className: 'bg-rose-50 text-rose-700 border-rose-200',
  },
  EXPIRED: {
    label: 'Hết hạn',
    className: 'bg-slate-100 text-slate-500 border-slate-200',
  },
};

export const WALLET_TX_TYPE_META: Record<
  WalletTransactionType,
  { label: string; className: string }
> = {
  TOP_UP: {
    label: 'Nạp tiền ví',
    className: 'bg-emerald-50 text-emerald-700 border-emerald-200',
  },
  COMMISSION: {
    label: 'Khấu trừ hoa hồng',
    className: 'bg-teal-50 text-[#0f766e] border-teal-200',
  },
  HOLD: {
    label: 'Tạm giữ đơn',
    className: 'bg-amber-50 text-amber-700 border-amber-200',
  },
  RELEASE: {
    label: 'Hoàn tạm giữ',
    className: 'bg-sky-50 text-sky-700 border-sky-200',
  },
  ADJUSTMENT: {
    label: 'Điều chỉnh thủ công',
    className: 'bg-indigo-50 text-indigo-700 border-indigo-200',
  },
  REFUND: {
    label: 'Hoàn tiền',
    className: 'bg-cyan-50 text-cyan-700 border-cyan-200',
  },
  VOUCHER_REIMBURSEMENT: {
    label: 'Bù trừ voucher',
    className: 'bg-slate-100 text-slate-700 border-slate-200',
  },
};

export function formatSignedVnd(amount: number): string {
  const formatted = new Intl.NumberFormat('vi-VN', {
    style: 'currency',
    currency: 'VND',
    maximumFractionDigits: 0,
  }).format(Math.abs(amount));
  if (amount > 0) return `+${formatted}`;
  if (amount < 0) return `-${formatted}`;
  return formatted;
}

export function formatCompactVnd(amount: number): string {
  return new Intl.NumberFormat('vi-VN', {
    style: 'currency',
    currency: 'VND',
    maximumFractionDigits: 0,
  }).format(amount);
}
