import { useEffect, useState } from 'react';
import { AlertCircle, LoaderCircle, X } from 'lucide-react';
import type { AdminProviderWalletRow } from '../../../types/admin-payments.types';
import { formatCompactVnd } from '../payment-labels';

interface WalletAdjustmentModalProps {
  wallet: AdminProviderWalletRow | null;
  isSubmitting: boolean;
  onSubmit: (payload: { walletId: string; amount: number; reason: string }) => Promise<void>;
  onClose: () => void;
}

const REASON_SUGGESTIONS = [
  'Bù giao dịch nạp tiền SePay đã chuyển khoản thành công',
  'Hoàn phí hoa hồng theo kết quả xử lý khiếu nại đơn hàng',
  'Khấu trừ điều chỉnh sai lệch đối soát công nợ ví',
];

export function WalletAdjustmentModal({
  wallet,
  isSubmitting,
  onSubmit,
  onClose,
}: WalletAdjustmentModalProps) {
  const [direction, setDirection] = useState<'CREDIT' | 'DEBIT'>('CREDIT');
  const [amountInput, setAmountInput] = useState('');
  const [reason, setReason] = useState('');
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  useEffect(() => {
    if (!wallet) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape' && !isSubmitting) onClose();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [wallet, isSubmitting, onClose]);

  if (!wallet) return null;

  const rawAmount = Number(amountInput.replace(/[^\d]/g, ''));
  const validPositive = Number.isInteger(rawAmount) && rawAmount > 0;
  const signedAmount = validPositive
    ? direction === 'CREDIT'
      ? rawAmount
      : -rawAmount
    : 0;
  const nextBalance = wallet.balanceAmount + signedAmount;
  const nextAvailable = nextBalance - wallet.heldAmount;
  const violatesHold = validPositive && nextBalance < wallet.heldAmount;

  const handleFormSubmit = async (event: React.FormEvent) => {
    event.preventDefault();
    setErrorMessage(null);

    if (!validPositive || rawAmount > 50_000_000) {
      setErrorMessage('Vui lòng nhập số tiền nguyên hợp lệ từ 1đ đến 50.000.000đ.');
      return;
    }
    if (violatesHold) {
      setErrorMessage(
        'Số dư sau điều chỉnh không được thấp hơn khoản đang tạm giữ của các đơn hàng.',
      );
      return;
    }
    if (reason.trim().length < 10) {
      setErrorMessage('Vui lòng nhập lý do điều chỉnh tối thiểu 10 ký tự.');
      return;
    }

    try {
      await onSubmit({
        walletId: wallet.id,
        amount: signedAmount,
        reason: reason.trim(),
      });
    } catch (error) {
      setErrorMessage(
        error instanceof Error ? error.message : 'Không thể thực hiện điều chỉnh ví.',
      );
    }
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/45 p-4 backdrop-blur-xs"
      role="dialog"
      aria-modal="true"
      aria-labelledby="wallet-adjust-title"
      onClick={() => {
        if (!isSubmitting) onClose();
      }}
    >
      <div
        className="w-full max-w-lg overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-xl"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4 border-b border-slate-100 px-6 py-4">
          <div>
            <p className="text-xs font-semibold uppercase tracking-wider text-[#0f766e]">
              Điều chỉnh sổ cái ví (Admin)
            </p>
            <h2 id="wallet-adjust-title" className="mt-0.5 text-lg font-bold text-slate-900">
              {wallet.provider.displayName} · {wallet.provider.phone}
            </h2>
          </div>
          <button
            type="button"
            disabled={isSubmitting}
            onClick={onClose}
            aria-label="Đóng hộp thoại điều chỉnh ví"
            className="inline-flex h-8 w-8 items-center justify-center rounded-lg text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <form onSubmit={(e) => void handleFormSubmit(e)} className="space-y-4 p-6">
          {/* Current Wallet Snapshot */}
          <div className="grid grid-cols-3 gap-2.5 rounded-xl border border-slate-200/80 bg-slate-50 p-3.5 text-xs">
            <div>
              <span className="text-slate-500">Số dư hiện tại</span>
              <p className="mt-0.5 font-bold text-slate-900">
                {formatCompactVnd(wallet.balanceAmount)}
              </p>
            </div>
            <div>
              <span className="text-slate-500">Đang tạm giữ</span>
              <p className="mt-0.5 font-bold text-amber-700">
                {formatCompactVnd(wallet.heldAmount)}
              </p>
            </div>
            <div>
              <span className="text-slate-500">Khả dụng</span>
              <p className="mt-0.5 font-bold text-[#0f766e]">
                {formatCompactVnd(wallet.availableAmount)}
              </p>
            </div>
          </div>

          {/* Direction Selector */}
          <div>
            <label className="mb-1.5 block text-xs font-semibold uppercase tracking-wider text-slate-600">
              Loại điều chỉnh
            </label>
            <div className="grid grid-cols-2 gap-2.5">
              <button
                type="button"
                onClick={() => setDirection('CREDIT')}
                className={`rounded-xl border px-3 py-2.5 text-xs font-semibold transition-colors ${
                  direction === 'CREDIT'
                    ? 'border-[#0f766e] bg-teal-50 text-[#0f766e]'
                    : 'border-slate-200 bg-white text-slate-600 hover:bg-slate-50'
                }`}
              >
                + Cộng tiền vào ví
              </button>
              <button
                type="button"
                onClick={() => setDirection('DEBIT')}
                className={`rounded-xl border px-3 py-2.5 text-xs font-semibold transition-colors ${
                  direction === 'DEBIT'
                    ? 'border-rose-300 bg-rose-50 text-rose-700'
                    : 'border-slate-200 bg-white text-slate-600 hover:bg-slate-50'
                }`}
              >
                - Khấu trừ số dư ví
              </button>
            </div>
          </div>

          {/* Amount Input */}
          <div>
            <label
              htmlFor="wallet-adjust-amount"
              className="mb-1.5 block text-xs font-semibold uppercase tracking-wider text-slate-600"
            >
              Số tiền (VND)
            </label>
            <input
              id="wallet-adjust-amount"
              type="text"
              inputMode="numeric"
              value={amountInput}
              onChange={(event) => setAmountInput(event.target.value.replace(/[^\d]/g, ''))}
              placeholder="Ví dụ: 100000"
              className="w-full rounded-xl border border-slate-200 px-3.5 py-2.5 text-sm font-semibold text-slate-900 focus:border-[#0f766e] focus:outline-none focus:ring-2 focus:ring-[#0f766e]/20"
            />
            {validPositive && (
              <div
                className={`mt-2 flex items-center justify-between rounded-lg px-3 py-2 text-xs ${
                  violatesHold
                    ? 'bg-rose-50 text-rose-700'
                    : 'bg-slate-50 text-slate-600'
                }`}
              >
                <span>
                  Số dư sau điều chỉnh: <strong>{formatCompactVnd(nextBalance)}</strong>
                </span>
                <span>
                  Khả dụng mới: <strong>{formatCompactVnd(nextAvailable)}</strong>
                </span>
              </div>
            )}
          </div>

          {/* Reason Input */}
          <div>
            <label
              htmlFor="wallet-adjust-reason"
              className="mb-1.5 block text-xs font-semibold uppercase tracking-wider text-slate-600"
            >
              Lý do điều chỉnh (ghi vào sổ cái &amp; Audit Log)
            </label>
            <textarea
              id="wallet-adjust-reason"
              rows={3}
              value={reason}
              onChange={(event) => setReason(event.target.value)}
              placeholder="Nhập lý do chi tiết (tối thiểu 10 ký tự)..."
              className="w-full rounded-xl border border-slate-200 px-3.5 py-2.5 text-sm text-slate-900 focus:border-[#0f766e] focus:outline-none focus:ring-2 focus:ring-[#0f766e]/20"
            />
            <div className="mt-2 flex flex-wrap gap-1.5">
              {REASON_SUGGESTIONS.map((suggestion) => (
                <button
                  key={suggestion}
                  type="button"
                  onClick={() => setReason(suggestion)}
                  className="rounded-lg border border-slate-200 bg-slate-50 px-2.5 py-1 text-[11px] text-slate-600 transition-colors hover:border-teal-300 hover:bg-teal-50 hover:text-[#0f766e]"
                >
                  {suggestion}
                </button>
              ))}
            </div>
          </div>

          {errorMessage && (
            <div className="flex items-start gap-2 rounded-xl border border-rose-200 bg-rose-50 px-3.5 py-2.5 text-xs font-medium text-rose-700">
              <AlertCircle className="mt-0.5 h-4 w-4 shrink-0" />
              <span>{errorMessage}</span>
            </div>
          )}

          <div className="flex items-center justify-end gap-2.5 border-t border-slate-100 pt-4">
            <button
              type="button"
              disabled={isSubmitting}
              onClick={onClose}
              className="rounded-xl border border-slate-200 bg-white px-4 py-2 text-xs font-semibold text-slate-700 hover:bg-slate-50"
            >
              Hủy
            </button>
            <button
              type="submit"
              disabled={isSubmitting || violatesHold}
              className="inline-flex items-center gap-1.5 rounded-xl bg-[#0f766e] px-4 py-2 text-xs font-semibold text-white shadow-xs transition-colors hover:bg-[#0d635c] disabled:opacity-50"
            >
              {isSubmitting && <LoaderCircle className="h-3.5 w-3.5 animate-spin" />}
              <span>Xác nhận điều chỉnh</span>
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}
