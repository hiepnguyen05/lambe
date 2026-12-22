import { useEffect } from 'react';
import {
  AlertTriangle,
  CheckCircle2,
  LoaderCircle,
  RefreshCw,
  X,
} from 'lucide-react';
import { formatDate } from '../../../../../lib/formatters';
import { useAdminTopUpDetail } from '../../../hooks/operations/useAdminPayments';
import { formatCompactVnd, TOP_UP_STATUS_META } from '../payment-labels';

interface TopUpDetailModalProps {
  topUpId: string | null;
  sepayEnabled: boolean;
  canManage: boolean;
  isReconciling: boolean;
  onReconcile: (id: string) => void;
  onViewWalletLedger: (walletId: string, providerLabel: string) => void;
  onClose: () => void;
}

export function TopUpDetailModal({
  topUpId,
  sepayEnabled,
  canManage,
  isReconciling,
  onReconcile,
  onViewWalletLedger,
  onClose,
}: TopUpDetailModalProps) {
  const { data, isLoading, isError, error } = useAdminTopUpDetail(topUpId);
  const detail = data?.data;

  useEffect(() => {
    if (!topUpId) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [topUpId, onClose]);

  if (!topUpId) return null;

  const canTriggerReconcile =
    canManage &&
    sepayEnabled &&
    detail &&
    detail.gateway === 'SEPAY' &&
    detail.status !== 'SUCCEEDED';

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/45 p-4 backdrop-blur-xs"
      role="dialog"
      aria-modal="true"
      aria-labelledby="topup-detail-title"
      onClick={onClose}
    >
      <div
        className="flex max-h-[90vh] w-full max-w-2xl flex-col overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-xl"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4 border-b border-slate-100 px-6 py-4">
          <div>
            <p className="text-xs font-semibold uppercase tracking-wider text-[#0f766e]">
              Chi tiết giao dịch nạp tiền
            </p>
            <h2 id="topup-detail-title" className="mt-0.5 text-lg font-bold text-slate-900">
              {detail?.orderId ?? 'Đang tải thông tin...'}
            </h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Đóng chi tiết giao dịch"
            className="inline-flex h-8 w-8 items-center justify-center rounded-lg text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="flex-1 space-y-5 overflow-y-auto p-6">
          {isLoading ? (
            <div className="flex items-center justify-center py-12 text-sm text-slate-500">
              <LoaderCircle className="mr-2 h-5 w-5 animate-spin text-[#0f766e]" />
              <span>Đang tải dữ liệu giao dịch...</span>
            </div>
          ) : isError || !detail ? (
            <div className="rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700">
              {error instanceof Error
                ? error.message
                : 'Không thể tải chi tiết giao dịch nạp tiền.'}
            </div>
          ) : (
            <>
              {detail.ledgerIntegrityIssue && <p className="rounded-xl bg-rose-50 p-4 text-sm text-rose-800">Giao dịch thành công nhưng chưa tìm thấy bút toán tương ứng. Cần kiểm tra sổ cái, không cộng tiền thủ công.</p>}
              {detail.needsReview && (
                <div className="flex items-start gap-3 rounded-xl border border-rose-200 bg-rose-50 p-4 text-xs text-rose-800">
                  <AlertTriangle className="mt-0.5 h-4 w-4 shrink-0 text-rose-600" />
                  <div>
                    <p className="font-bold">Giao dịch được đánh dấu cần đối soát thủ công</p>
                    <p className="mt-1">
                      {detail.resultMessage ||
                        'Hệ thống phát hiện sai lệch hoặc thanh toán sau khi đơn đã kết thúc. Vui lòng kiểm tra lịch sử sự kiện SePay trước khi điều chỉnh ví.'}
                    </p>
                  </div>
                </div>
              )}

              {/* Primary metrics */}
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
                <div className="rounded-xl border border-slate-200/80 bg-slate-50 p-3.5">
                  <span className="text-[11px] font-medium text-slate-500">Số tiền nạp</span>
                  <p className="mt-1 text-lg font-bold text-slate-900">
                    {formatCompactVnd(detail.amount)}
                  </p>
                </div>
                <div className="rounded-xl border border-slate-200/80 bg-slate-50 p-3.5">
                  <span className="text-[11px] font-medium text-slate-500">Trạng thái</span>
                  <div className="mt-1.5">
                    <span
                      className={`inline-flex rounded-full border px-2.5 py-0.5 text-xs font-semibold ${
                        TOP_UP_STATUS_META[detail.status]?.className ??
                        'border-slate-200 bg-slate-100 text-slate-600'
                      }`}
                    >
                      {TOP_UP_STATUS_META[detail.status]?.label ?? detail.status}
                    </span>
                  </div>
                </div>
                <div className="rounded-xl border border-slate-200/80 bg-slate-50 p-3.5">
                  <span className="text-[11px] font-medium text-slate-500">Cổng thanh toán</span>
                  <p className="mt-1 text-sm font-bold text-slate-900">{detail.gateway}</p>
                  <p className="mt-0.5 truncate text-[11px] text-slate-500">
                    Mã cổng: {detail.externalTransactionId || 'Chưa có'}
                  </p>
                </div>
              </div>

              {/* Provider & Wallet info */}
              <div className="rounded-xl border border-slate-200/80 bg-white p-4">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div>
                    <p className="text-xs font-bold uppercase tracking-wider text-slate-400">
                      Đối tác &amp; Ví nhận tiền
                    </p>
                    <p className="mt-1 text-sm font-bold text-slate-900">
                      {detail.provider.displayName} · {detail.provider.phone}
                    </p>
                    <p className="mt-0.5 text-xs text-slate-500">
                      Số dư hiện tại: <strong className="text-slate-800">{formatCompactVnd(detail.wallet.balanceAmount)}</strong> · Khả dụng:{' '}
                      <strong className="text-[#0f766e]">{formatCompactVnd(detail.wallet.availableAmount)}</strong> · Tạm giữ:{' '}
                      {formatCompactVnd(detail.wallet.heldAmount)}
                    </p>
                  </div>
                  <button
                    type="button"
                    onClick={() => {
                      onClose();
                      onViewWalletLedger(
                        detail.walletId,
                        `${detail.provider.displayName} (${detail.provider.phone})`,
                      );
                    }}
                    className="rounded-lg border border-slate-200 bg-slate-50 px-3 py-1.5 text-xs font-semibold text-slate-700 transition-colors hover:border-[#0f766e] hover:bg-teal-50 hover:text-[#0f766e]"
                  >
                    Xem sổ cái ví →
                  </button>
                </div>
              </div>

              {/* Technical metadata */}
              <div className="grid grid-cols-1 gap-x-6 gap-y-2.5 rounded-xl border border-slate-200/80 bg-slate-50/60 p-4 text-xs sm:grid-cols-2">
                <div>
                  <span className="text-slate-400">Mã yêu cầu (ID):</span>
                  <p className="mt-0.5 font-mono text-slate-700 break-all">{detail.id}</p>
                </div>
                <div>
                  <span className="text-slate-400">Request ID:</span>
                  <p className="mt-0.5 font-mono text-slate-700 break-all">{detail.requestId}</p>
                </div>
                <div>
                  <span className="text-slate-400">Thời gian tạo:</span>
                  <p className="mt-0.5 font-medium text-slate-700">{formatDate(detail.createdAt)}</p>
                </div>
                <div>
                  <span className="text-slate-400">Thanh toán lúc:</span>
                  <p className="mt-0.5 font-medium text-slate-700">
                    {detail.paidAt ? formatDate(detail.paidAt) : 'Chưa ghi nhận'}
                  </p>
                </div>
                <div>
                  <span className="text-slate-400">Hết hạn lúc:</span>
                  <p className="mt-0.5 font-medium text-slate-700">{formatDate(detail.expiresAt)}</p>
                </div>
                <div>
                  <span className="text-slate-400">Số lần thử đối soát lỗi:</span>
                  <p className="mt-0.5 font-medium text-slate-700">{detail.reconcileFailures}</p>
                </div>
                <div className="sm:col-span-2">
                  <span className="text-slate-400">Nội dung &amp; thông báo kết quả:</span>
                  <p className="mt-0.5 text-slate-700">
                    {detail.resultMessage || detail.orderInfo}
                  </p>
                </div>
              </div>

              {/* Linked Ledger Entry */}
              {detail.ledgerEntry && (
                <div className="rounded-xl border border-emerald-200 bg-emerald-50/50 p-4">
                  <div className="flex items-center gap-2 text-xs font-bold text-emerald-800">
                    <CheckCircle2 className="h-4 w-4 text-emerald-600" />
                    <span>Đã hạch toán vào sổ cái ví</span>
                  </div>
                  <div className="mt-2 grid grid-cols-1 gap-2 text-xs text-slate-700 sm:grid-cols-3">
                    <div>
                      <span className="text-slate-500">Số dư trước:</span>{' '}
                      <strong>{formatCompactVnd(detail.ledgerEntry.balanceBeforeAmount)}</strong>
                    </div>
                    <div>
                      <span className="text-slate-500">Số dư sau:</span>{' '}
                      <strong className="text-emerald-700">
                        {formatCompactVnd(detail.ledgerEntry.balanceAfterAmount)}
                      </strong>
                    </div>
                    <div>
                      <span className="text-slate-500">Thời điểm:</span>{' '}
                      <strong>{formatDate(detail.ledgerEntry.createdAt)}</strong>
                    </div>
                  </div>
                </div>
              )}

              {/* Payment Audit Events */}
              <div>
                <h3 className="text-xs font-bold uppercase tracking-wider text-slate-500">
                  Lịch sử sự kiện &amp; đối soát ({detail.paymentEvents.length})
                </h3>
                {detail.paymentEvents.length === 0 ? (
                  <p className="mt-2 rounded-xl border border-slate-200/80 bg-slate-50 p-3 text-xs text-slate-500">
                    Chưa có nhật ký đối soát hoặc sự kiện bất thường cho giao dịch này.
                  </p>
                ) : (
                  <div className="mt-2 divide-y divide-slate-100 rounded-xl border border-slate-200/80 bg-white">
                    {detail.paymentEvents.map((ev) => (
                      <div key={ev.id} className="p-3 text-xs">
                        <div className="flex items-center justify-between gap-2">
                          <span className="font-semibold text-slate-800">{ev.action}</span>
                          <span className="text-slate-400">{formatDate(ev.createdAt)}</span>
                        </div>
                        <p className="mt-1 text-slate-600">
                          Kết quả: <strong>{ev.result}</strong>
                          {ev.metadata && typeof ev.metadata.reason === 'string'
                            ? ` · Lý do: ${ev.metadata.reason}`
                            : ''}
                          {ev.metadata && typeof ev.metadata.transactionId === 'string'
                            ? ` · Mã GD: ${ev.metadata.transactionId}`
                            : ''}
                        </p>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </>
          )}
        </div>

        <div className="flex flex-wrap items-center justify-end gap-2.5 border-t border-slate-100 bg-slate-50/70 px-6 py-3.5">
          {canTriggerReconcile && (
            <button
              type="button"
              disabled={isReconciling}
              onClick={() => onReconcile(detail.id)}
              className="inline-flex items-center gap-1.5 rounded-xl bg-[#0f766e] px-4 py-2 text-xs font-semibold text-white shadow-xs transition-colors hover:bg-[#0d635c] disabled:opacity-60"
            >
              <RefreshCw className={`h-3.5 w-3.5 ${isReconciling ? 'animate-spin' : ''}`} />
              <span>{isReconciling ? 'Đang đối soát...' : 'Đối soát lại với SePay'}</span>
            </button>
          )}
          <button
            type="button"
            onClick={onClose}
            className="rounded-xl border border-slate-200 bg-white px-4 py-2 text-xs font-semibold text-slate-700 transition-colors hover:bg-slate-50"
          >
            Đóng
          </button>
        </div>
      </div>
    </div>
  );
}
