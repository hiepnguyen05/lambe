import {
  AlertTriangle,
  ArrowDownToLine,
  Clock,
  Landmark,
  Wallet,
} from 'lucide-react';
import type { AdminPaymentsSummary } from '../../../types/admin-payments.types';
import { formatCompactVnd } from '../payment-labels';

interface PaymentsSummaryCardsProps {
  summary?: AdminPaymentsSummary;
  isLoading: boolean;
  onFilterReviewRequired: () => void;
  onFilterLowBalanceWallets: () => void;
}

export function PaymentsSummaryCards({
  summary,
  isLoading,
  onFilterReviewRequired,
  onFilterLowBalanceWallets,
}: PaymentsSummaryCardsProps) {
  const reviewCount = summary?.topUps.reviewRequiredCount ?? 0;
  const lowBalanceCount = summary?.wallets.lowBalanceCount ?? 0;

  const cards = [
    {
      label: 'Tổng nạp thành công',
      value: formatCompactVnd(summary?.topUps.succeededAmount ?? 0),
      subtext: `${(summary?.topUps.succeededCount ?? 0).toLocaleString('vi-VN')} giao dịch · 30 ngày: ${formatCompactVnd(summary?.topUps.last30DaysAmount ?? 0)}`,
      icon: ArrowDownToLine,
      iconBg: 'bg-emerald-50 text-emerald-600 border-emerald-100',
      alert: false,
      onClick: undefined,
    },
    {
      label: 'Đang chờ thanh toán',
      value: formatCompactVnd(summary?.topUps.pendingAmount ?? 0),
      subtext: `${(summary?.topUps.pendingCount ?? 0).toLocaleString('vi-VN')} yêu cầu chưa hoàn tất`,
      icon: Clock,
      iconBg: 'bg-amber-50 text-amber-600 border-amber-100',
      alert: false,
      onClick: undefined,
    },
    {
      label: 'Cần đối soát thủ công',
      value: `${reviewCount.toLocaleString('vi-VN')} giao dịch`,
      subtext: reviewCount > 0 ? 'Bấm để lọc danh sách cần xử lý' : 'Không có giao dịch bất thường',
      icon: AlertTriangle,
      iconBg:
        reviewCount > 0
          ? 'bg-rose-50 text-rose-600 border-rose-100'
          : 'bg-slate-50 text-slate-500 border-slate-100',
      alert: reviewCount > 0,
      onClick: reviewCount > 0 ? onFilterReviewRequired : undefined,
    },
    {
      label: 'Tổng số dư ví đối tác',
      value: formatCompactVnd(summary?.wallets.totalBalanceAmount ?? 0),
      subtext: `Khả dụng: ${formatCompactVnd(summary?.wallets.totalAvailableAmount ?? 0)} · Tạm giữ: ${formatCompactVnd(summary?.wallets.totalHeldAmount ?? 0)}`,
      icon: Wallet,
      iconBg: 'bg-teal-50 text-[#0f766e] border-teal-100',
      alert: false,
      onClick: lowBalanceCount > 0 ? onFilterLowBalanceWallets : undefined,
    },
    {
      label: 'Tổng hoa hồng đã thu',
      value: formatCompactVnd(summary?.commission.totalAmount ?? 0),
      subtext: `${(summary?.commission.transactionCount ?? 0).toLocaleString('vi-VN')} bút toán sổ cái`,
      icon: Landmark,
      iconBg: 'bg-cyan-50 text-cyan-700 border-cyan-100',
      alert: false,
      onClick: undefined,
    },
  ];

  return (
    <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-5">
      {cards.map((card) => {
        const Icon = card.icon;
        const clickable = Boolean(card.onClick);
        return (
          <div
            key={card.label}
            onClick={card.onClick}
            role={clickable ? 'button' : undefined}
            tabIndex={clickable ? 0 : undefined}
            onKeyDown={
              clickable
                ? (event) => {
                    if (event.key === 'Enter' || event.key === ' ') {
                      event.preventDefault();
                      card.onClick?.();
                    }
                  }
                : undefined
            }
            className={`relative overflow-hidden rounded-2xl border bg-white p-5 shadow-xs transition-all ${
              card.alert
                ? 'border-rose-200 ring-1 ring-rose-100'
                : 'border-slate-200/80'
            } ${clickable ? 'cursor-pointer hover:border-teal-600/40 hover:shadow-md' : 'hover:shadow-sm'}`}
          >
            <div className="flex items-center justify-between gap-2">
              <span className="text-xs font-semibold text-slate-500">{card.label}</span>
              <div
                className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border ${card.iconBg}`}
              >
                <Icon className="h-4 w-4" />
              </div>
            </div>

            <div className="mt-3">
              <div className="text-xl font-bold tracking-tight text-slate-900">
                {isLoading ? (
                  <div className="h-7 w-28 animate-pulse rounded bg-slate-200" />
                ) : (
                  card.value
                )}
              </div>
              <p
                className={`mt-2 text-[11px] leading-snug ${
                  card.alert ? 'font-semibold text-rose-600' : 'text-slate-500'
                }`}
              >
                {card.subtext}
              </p>
            </div>
          </div>
        );
      })}
    </div>
  );
}
