import { useState } from 'react';
import {
  AlertTriangle,
  ArrowDownToLine,
  BookOpen,
  ChevronLeft,
  ChevronRight,
  Eye,
  RefreshCw,
  Search,
  SlidersHorizontal,
  Wallet,
  X,
} from 'lucide-react';
import { useDialog } from '../../../../components/ui/dialog-context';
import { formatDate } from '../../../../lib/formatters';
import { canAccessFeature } from '../../auth/admin-permissions';
import { useAdminAuth } from '../../hooks/auth/useAdminAuth';
import {
  useAdjustWalletMutation,
  useAdminPaymentsSummary,
  useAdminProviderWallets,
  useAdminTopUps,
  useAdminWalletTransactions,
  useReconcileTopUpMutation,
} from '../../hooks/operations/useAdminPayments';
import { useDebounce } from '../../hooks/useDebounce';
import type {
  AdminProviderWalletRow,
  WalletTopUpStatus,
  WalletTransactionType,
} from '../../types/admin-payments.types';
import { PaymentsSummaryCards } from './components/PaymentsSummaryCards';
import { TopUpDetailModal } from './components/TopUpDetailModal';
import { WalletAdjustmentModal } from './components/WalletAdjustmentModal';
import { PaymentIncidentsPanel } from './components/PaymentIncidentsPanel';
import {
  formatCompactVnd,
  formatSignedVnd,
  TOP_UP_STATUS_META,
  WALLET_TX_TYPE_META,
} from './payment-labels';

type PaymentTab = 'topups' | 'ledger' | 'wallets' | 'incidents';

export function AdminPaymentsPage() {
  const { account } = useAdminAuth();
  const { showDialog } = useDialog();
  const canManage = canAccessFeature(account?.roles, 'paymentsManage');

  const [activeTab, setActiveTab] = useState<PaymentTab>('topups');

  // Top-ups filter state
  const [topUpPage, setTopUpPage] = useState(1);
  const [topUpSearch, setTopUpSearch] = useState('');
  const [topUpStatus, setTopUpStatus] = useState<WalletTopUpStatus | ''>('');
  const [topUpGateway, setTopUpGateway] = useState<'SEPAY' | 'MOMO' | ''>('');
  const [needsReviewOnly, setNeedsReviewOnly] = useState(false);
  const [topUpFrom, setTopUpFrom] = useState('');
  const [topUpTo, setTopUpTo] = useState('');
  const [detailTopUpId, setDetailTopUpId] = useState<string | null>(null);

  // Ledger filter state
  const [txPage, setTxPage] = useState(1);
  const [txSearch, setTxSearch] = useState('');
  const [txType, setTxType] = useState<WalletTransactionType | ''>('');
  const [txWalletFilter, setTxWalletFilter] = useState<{
    id: string;
    label: string;
  } | null>(null);
  const [txFrom, setTxFrom] = useState('');
  const [txTo, setTxTo] = useState('');

  // Wallets filter state
  const [walletPage, setWalletPage] = useState(1);
  const [walletSearch, setWalletSearch] = useState('');
  const [lowBalanceOnly, setLowBalanceOnly] = useState(false);
  const [adjustingWallet, setAdjustingWallet] =
    useState<AdminProviderWalletRow | null>(null);

  const debouncedTopUpSearch = useDebounce(topUpSearch, 300);
  const debouncedTxSearch = useDebounce(txSearch, 300);
  const debouncedWalletSearch = useDebounce(walletSearch, 300);

  const summaryQuery = useAdminPaymentsSummary();
  const topUpsQuery = useAdminTopUps(
    {
      page: topUpPage,
      status: topUpStatus,
      provider: topUpGateway,
      needsReview: needsReviewOnly,
      search: debouncedTopUpSearch,
      from: topUpFrom,
      to: topUpTo,
    },
    activeTab === 'topups',
  );
  const transactionsQuery = useAdminWalletTransactions(
    {
      page: txPage,
      type: txType,
      walletId: txWalletFilter?.id,
      search: debouncedTxSearch,
      from: txFrom,
      to: txTo,
    },
    activeTab === 'ledger',
  );
  const walletsQuery = useAdminProviderWallets(
    {
      page: walletPage,
      search: debouncedWalletSearch,
      lowBalanceOnly,
    },
    activeTab === 'wallets',
  );

  const reconcileMutation = useReconcileTopUpMutation();
  const adjustMutation = useAdjustWalletMutation();

  const summary = summaryQuery.data?.data;
  const sepayEnabled = summary?.sepayEnabled ?? false;

  const isRefreshing =
    summaryQuery.isFetching ||
    (activeTab === 'topups' && topUpsQuery.isFetching) ||
    (activeTab === 'ledger' && transactionsQuery.isFetching) ||
    (activeTab === 'wallets' && walletsQuery.isFetching);

  const handleRefreshAll = () => {
    void summaryQuery.refetch();
    if (activeTab === 'topups') void topUpsQuery.refetch();
    if (activeTab === 'ledger') void transactionsQuery.refetch();
    if (activeTab === 'wallets') void walletsQuery.refetch();
  };

  const handleReconcile = async (id: string) => {
    try {
      const res = await reconcileMutation.mutateAsync(id);
      showDialog({
        title: 'Kết quả đối soát SePay',
        message: res.message || 'Đã kiểm tra trạng thái giao dịch với SePay.',
        type: res.data?.status === 'SUCCEEDED' ? 'success' : 'info',
      });
    } catch (error) {
      showDialog({
        title: 'Không thể đối soát giao dịch',
        message:
          error instanceof Error
            ? error.message
            : 'Có lỗi xảy ra khi kết nối SePay.',
        type: 'error',
      });
    }
  };

  const handleAdjustSubmit = async (payload: {
    walletId: string;
    amount: number;
    reason: string;
  }) => {
    const res = await adjustMutation.mutateAsync(payload);
    setAdjustingWallet(null);
    showDialog({
      title: 'Điều chỉnh ví thành công',
      message: res.message || 'Đã cập nhật số dư ví và ghi sổ cái.',
      type: 'success',
    });
  };

  const openWalletLedger = (walletId: string, label: string) => {
    setTxWalletFilter({ id: walletId, label });
    setTxPage(1);
    setActiveTab('ledger');
  };

  return (
    <div className="space-y-6 pb-10">
      {/* Page Header */}
      <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
        <div>
          <div className="flex flex-wrap items-center gap-2.5">
            <h1 className="text-2xl font-extrabold tracking-tight text-slate-900">
              Thanh toán &amp; Giao dịch nạp tiền
            </h1>
            <span
              className={`inline-flex items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-xs font-semibold ${
                sepayEnabled
                  ? 'border-emerald-200 bg-emerald-50 text-emerald-700'
                  : 'border-slate-200 bg-slate-100 text-slate-600'
              }`}
            >
              <span
                className={`h-1.5 w-1.5 rounded-full ${
                  sepayEnabled ? 'bg-emerald-500' : 'bg-slate-400'
                }`}
              />
              {sepayEnabled ? 'SePay đang bật' : 'SePay đang tắt'}
            </span>
          </div>
          <p className="mt-1 text-xs text-slate-500 sm:text-sm">
            Theo dõi nạp tiền ví đối tác (SePay &amp; MoMo lịch sử), đối soát giao dịch,
            sổ cái hoa hồng và quản lý số dư ví.
          </p>
        </div>

        <button
          type="button"
          onClick={handleRefreshAll}
          disabled={isRefreshing}
          className="inline-flex w-fit items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 py-2 text-xs font-semibold text-slate-700 shadow-2xs transition-colors hover:bg-slate-50 disabled:opacity-50"
        >
          <RefreshCw
            className={`h-3.5 w-3.5 text-slate-500 ${isRefreshing ? 'animate-spin' : ''}`}
          />
          <span>Làm mới</span>
        </button>
      </div>

      {/* KPI Summary Cards */}
      <PaymentsSummaryCards
        summary={summary}
        isLoading={summaryQuery.isLoading}
        onFilterReviewRequired={() => {
          setActiveTab('topups');
          setNeedsReviewOnly(true);
          setTopUpPage(1);
        }}
        onFilterLowBalanceWallets={() => {
          setActiveTab('wallets');
          setLowBalanceOnly(true);
          setWalletPage(1);
        }}
      />

      {/* Tabs Navigation */}
      <div className="flex flex-wrap items-center gap-2 border-b border-slate-200/80 pb-3">
        {[
          {
            id: 'topups' as const,
            label: 'Giao dịch nạp tiền',
            icon: ArrowDownToLine,
            badge:
              (summary?.topUps.reviewRequiredCount ?? 0) > 0
                ? `${summary!.topUps.reviewRequiredCount} cần đối soát`
                : undefined,
          },
          {
            id: 'ledger' as const,
            label: 'Sổ cái giao dịch ví',
            icon: BookOpen,
          },
          { id: 'incidents' as const, label: 'Sự cố nạp tiền', icon: AlertTriangle, badge: summary?.topUps.openIncidentCount ? String(summary.topUps.openIncidentCount) : undefined },
          {
            id: 'wallets' as const,
            label: 'Ví đối tác',
            icon: Wallet,
            badge:
              (summary?.wallets.lowBalanceCount ?? 0) > 0
                ? `${summary!.wallets.lowBalanceCount} số dư thấp`
                : undefined,
          },
        ].map((tab) => {
          const Icon = tab.icon;
          const active = activeTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              onClick={() => setActiveTab(tab.id)}
              className={`inline-flex items-center gap-2 rounded-xl border px-4 py-2 text-xs font-semibold transition-all ${
                active
                  ? 'border-[#0f766e] bg-[#0f766e] text-white shadow-xs'
                  : 'border-slate-200 bg-white text-slate-600 hover:border-slate-300 hover:text-slate-900'
              }`}
            >
              <Icon className="h-4 w-4" />
              <span>{tab.label}</span>
              {tab.badge && (
                <span
                  className={`rounded-full px-2 py-0.5 text-[10px] font-bold ${
                    active
                      ? 'bg-[#0d5f58] text-teal-100'
                      : 'bg-amber-100 text-amber-800'
                  }`}
                >
                  {tab.badge}
                </span>
              )}
            </button>
          );
        })}
      </div>

      {/* TAB 1: TOP-UPS */}
      {activeTab === 'incidents' && <PaymentIncidentsPanel canManage={canManage} />}
      {activeTab === 'topups' && (
        <div className="space-y-4">
          <div className="rounded-2xl border border-slate-200/80 bg-white p-4 shadow-xs">
            <div className="grid gap-3 md:grid-cols-12">
              <div className="relative md:col-span-4">
                <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
                <input
                  type="text"
                  value={topUpSearch}
                  onChange={(event) => {
                    setTopUpSearch(event.target.value);
                    setTopUpPage(1);
                  }}
                  placeholder="Mã đơn nạp, mã SePay/MoMo, tên hoặc SĐT đối tác..."
                  className="w-full rounded-xl border border-slate-200 py-2 pl-9 pr-3 text-xs text-slate-800 placeholder-slate-400 focus:border-[#0f766e] focus:outline-none"
                />
              </div>

              <select
                value={topUpStatus}
                onChange={(event) => {
                  setTopUpStatus(event.target.value as WalletTopUpStatus | '');
                  setTopUpPage(1);
                }}
                aria-label="Lọc trạng thái nạp tiền"
                className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs text-slate-700 focus:border-[#0f766e] focus:outline-none md:col-span-2"
              >
                <option value="">Tất cả trạng thái</option>
                <option value="SUCCEEDED">Thành công</option>
                <option value="PENDING_PAYMENT">Chờ thanh toán</option>
                <option value="CREATED">Mới tạo</option>
                <option value="EXPIRED">Hết hạn</option>
                <option value="FAILED">Thất bại</option>
              </select>

              <select
                value={topUpGateway}
                onChange={(event) => {
                  setTopUpGateway(event.target.value as 'SEPAY' | 'MOMO' | '');
                  setTopUpPage(1);
                }}
                aria-label="Lọc cổng thanh toán"
                className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs text-slate-700 focus:border-[#0f766e] focus:outline-none md:col-span-2"
              >
                <option value="">Tất cả cổng</option>
                <option value="SEPAY">SePay</option>
                <option value="MOMO">MoMo (Lịch sử)</option>
              </select>

              <input
                type="date"
                value={topUpFrom}
                onChange={(event) => {
                  setTopUpFrom(event.target.value);
                  setTopUpPage(1);
                }}
                aria-label="Từ ngày"
                className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs text-slate-700 focus:border-[#0f766e] focus:outline-none md:col-span-2"
              />

              <input
                type="date"
                value={topUpTo}
                onChange={(event) => {
                  setTopUpTo(event.target.value);
                  setTopUpPage(1);
                }}
                aria-label="Đến ngày"
                className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs text-slate-700 focus:border-[#0f766e] focus:outline-none md:col-span-2"
              />
            </div>

            <div className="mt-3 flex flex-wrap items-center justify-between gap-2 border-t border-slate-100 pt-3">
              <label className="inline-flex cursor-pointer items-center gap-2 text-xs font-medium text-slate-700">
                <input
                  type="checkbox"
                  checked={needsReviewOnly}
                  onChange={(event) => {
                    setNeedsReviewOnly(event.target.checked);
                    setTopUpPage(1);
                  }}
                  className="h-4 w-4 rounded border-slate-300 text-[#0f766e] focus:ring-[#0f766e]"
                />
                <span>Chỉ hiển thị giao dịch cần đối soát thủ công</span>
              </label>

              {(topUpSearch ||
                topUpStatus ||
                topUpGateway ||
                needsReviewOnly ||
                topUpFrom ||
                topUpTo) && (
                <button
                  type="button"
                  onClick={() => {
                    setTopUpSearch('');
                    setTopUpStatus('');
                    setTopUpGateway('');
                    setNeedsReviewOnly(false);
                    setTopUpFrom('');
                    setTopUpTo('');
                    setTopUpPage(1);
                  }}
                  className="text-xs font-semibold text-[#0f766e] hover:underline"
                >
                  Xóa bộ lọc
                </button>
              )}
            </div>
          </div>

          {topUpsQuery.isError && (
            <div className="rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700">
              {topUpsQuery.error instanceof Error
                ? topUpsQuery.error.message
                : 'Không thể tải danh sách giao dịch nạp tiền.'}
            </div>
          )}

          <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-xs">
            <div className="overflow-x-auto">
              <table className="min-w-full divide-y divide-slate-200/80 text-left text-xs">
                <thead className="bg-slate-50/80 text-[11px] font-bold uppercase tracking-wider text-slate-500">
                  <tr>
                    <th className="px-4 py-3.5">Mã đơn nạp / Thời gian</th>
                    <th className="px-4 py-3.5">Đối tác</th>
                    <th className="px-4 py-3.5">Cổng</th>
                    <th className="px-4 py-3.5 text-right">Số tiền</th>
                    <th className="px-4 py-3.5">Trạng thái</th>
                    <th className="px-4 py-3.5">Mã giao dịch cổng</th>
                    <th className="px-4 py-3.5 text-right">Thao tác</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {topUpsQuery.isLoading ? (
                    <tr>
                      <td colSpan={7} className="px-4 py-10 text-center text-slate-400">
                        Đang tải danh sách giao dịch nạp tiền...
                      </td>
                    </tr>
                  ) : (topUpsQuery.data?.data.length ?? 0) === 0 ? (
                    <tr>
                      <td colSpan={7} className="px-4 py-10 text-center text-slate-500">
                        Chưa có giao dịch nạp tiền phù hợp bộ lọc.
                      </td>
                    </tr>
                  ) : (
                    topUpsQuery.data!.data.map((row) => {
                      const statusMeta = TOP_UP_STATUS_META[row.status];
                      const canReconcile =
                        canManage &&
                        sepayEnabled &&
                        row.gateway === 'SEPAY' &&
                        row.status !== 'SUCCEEDED';
                      return (
                        <tr
                          key={row.id}
                          className="transition-colors hover:bg-slate-50/70"
                        >
                          <td className="px-4 py-3.5">
                            <p className="font-mono font-semibold text-slate-900">
                              {row.orderId}
                            </p>
                            <p className="mt-0.5 text-[11px] text-slate-400">
                              {formatDate(row.createdAt)}
                            </p>
                          </td>
                          <td className="px-4 py-3.5">
                            <p className="font-semibold text-slate-800">
                              {row.provider.displayName}
                            </p>
                            <p className="mt-0.5 text-[11px] text-slate-500">
                              {row.provider.phone}
                            </p>
                          </td>
                          <td className="px-4 py-3.5">
                            <span className="inline-flex rounded-md border border-slate-200 bg-slate-50 px-2 py-0.5 text-[11px] font-semibold text-slate-700">
                              {row.gateway}
                            </span>
                          </td>
                          <td className="px-4 py-3.5 text-right font-bold text-slate-900">
                            {formatCompactVnd(row.amount)}
                          </td>
                          <td className="px-4 py-3.5">
                            <div className="flex flex-wrap items-center gap-1.5">
                              <span
                                className={`inline-flex rounded-full border px-2.5 py-0.5 text-[11px] font-semibold ${
                                  statusMeta?.className ??
                                  'border-slate-200 bg-slate-100 text-slate-600'
                                }`}
                              >
                                {statusMeta?.label ?? row.status}
                              </span>
                              {row.needsReview && (
                                <span className="inline-flex items-center gap-1 rounded-full border border-rose-200 bg-rose-50 px-2 py-0.5 text-[10px] font-bold text-rose-700">
                                  <AlertTriangle className="h-3 w-3" />
                                  Đối soát
                                </span>
                              )}
                            </div>
                          </td>
                          <td className="px-4 py-3.5 font-mono text-[11px] text-slate-600">
                            {row.externalTransactionId || (
                              <span className="font-sans text-slate-400">—</span>
                            )}
                          </td>
                          <td className="px-4 py-3.5 text-right">
                            <div className="inline-flex items-center gap-1.5">
                              {canReconcile && (
                                <button
                                  type="button"
                                  disabled={reconcileMutation.isPending}
                                  onClick={() => void handleReconcile(row.id)}
                                  className="inline-flex items-center gap-1 rounded-lg border border-teal-200 bg-teal-50 px-2.5 py-1.5 text-[11px] font-semibold text-[#0f766e] transition-colors hover:bg-teal-100 disabled:opacity-50"
                                >
                                  <RefreshCw className="h-3 w-3" />
                                  Đối soát
                                </button>
                              )}
                              <button
                                type="button"
                                onClick={() => setDetailTopUpId(row.id)}
                                className="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 text-[11px] font-semibold text-slate-700 transition-colors hover:bg-slate-50"
                              >
                                <Eye className="h-3.5 w-3.5 text-slate-500" />
                                Chi tiết
                              </button>
                            </div>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>

            <PaginationBar
              page={topUpsQuery.data?.meta.page ?? topUpPage}
              totalPages={topUpsQuery.data?.meta.totalPages ?? 1}
              total={topUpsQuery.data?.meta.total ?? 0}
              onPageChange={setTopUpPage}
            />
          </div>
        </div>
      )}

      {/* TAB 2: WALLET LEDGER */}
      {activeTab === 'ledger' && (
        <div className="space-y-4">
          <div className="rounded-2xl border border-slate-200/80 bg-white p-4 shadow-xs">
            <div className="grid gap-3 md:grid-cols-12">
              <div className="relative md:col-span-5">
                <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
                <input
                  type="text"
                  value={txSearch}
                  onChange={(event) => {
                    setTxSearch(event.target.value);
                    setTxPage(1);
                  }}
                  placeholder="Tìm theo lý do, mã đơn hàng, tên hoặc SĐT đối tác..."
                  className="w-full rounded-xl border border-slate-200 py-2 pl-9 pr-3 text-xs text-slate-800 placeholder-slate-400 focus:border-[#0f766e] focus:outline-none"
                />
              </div>

              <select
                value={txType}
                onChange={(event) => {
                  setTxType(event.target.value as WalletTransactionType | '');
                  setTxPage(1);
                }}
                aria-label="Lọc loại bút toán sổ cái"
                className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs text-slate-700 focus:border-[#0f766e] focus:outline-none md:col-span-3"
              >
                <option value="">Tất cả loại bút toán</option>
                <option value="TOP_UP">Nạp tiền ví</option>
                <option value="COMMISSION">Khấu trừ hoa hồng</option>
                <option value="HOLD">Tạm giữ đơn</option>
                <option value="RELEASE">Hoàn tạm giữ</option>
                <option value="ADJUSTMENT">Điều chỉnh thủ công</option>
                <option value="REFUND">Hoàn tiền</option>
                <option value="VOUCHER_REIMBURSEMENT">Bù trừ voucher</option>
              </select>

              <input
                type="date"
                value={txFrom}
                onChange={(event) => {
                  setTxFrom(event.target.value);
                  setTxPage(1);
                }}
                aria-label="Sổ cái từ ngày"
                className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs text-slate-700 focus:border-[#0f766e] focus:outline-none md:col-span-2"
              />

              <input
                type="date"
                value={txTo}
                onChange={(event) => {
                  setTxTo(event.target.value);
                  setTxPage(1);
                }}
                aria-label="Sổ cái đến ngày"
                className="rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs text-slate-700 focus:border-[#0f766e] focus:outline-none md:col-span-2"
              />
            </div>

            {txWalletFilter && (
              <div className="mt-3 flex items-center gap-2 border-t border-slate-100 pt-3">
                <span className="inline-flex items-center gap-1.5 rounded-lg border border-teal-200 bg-teal-50 px-2.5 py-1 text-xs font-semibold text-[#0f766e]">
                  Đang lọc ví: {txWalletFilter.label}
                  <button
                    type="button"
                    onClick={() => {
                      setTxWalletFilter(null);
                      setTxPage(1);
                    }}
                    aria-label="Bỏ lọc ví"
                    className="rounded p-0.5 hover:bg-teal-100"
                  >
                    <X className="h-3 w-3" />
                  </button>
                </span>
              </div>
            )}
          </div>

          {transactionsQuery.isError && (
            <div className="rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700">
              {transactionsQuery.error instanceof Error
                ? transactionsQuery.error.message
                : 'Không thể tải sổ cái giao dịch ví.'}
            </div>
          )}

          <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-xs">
            <div className="overflow-x-auto">
              <table className="min-w-full divide-y divide-slate-200/80 text-left text-xs">
                <thead className="bg-slate-50/80 text-[11px] font-bold uppercase tracking-wider text-slate-500">
                  <tr>
                    <th className="px-4 py-3.5">Thời gian</th>
                    <th className="px-4 py-3.5">Đối tác</th>
                    <th className="px-4 py-3.5">Loại bút toán</th>
                    <th className="px-4 py-3.5 text-right">Biến động</th>
                    <th className="px-4 py-3.5 text-right">Số dư (Trước → Sau)</th>
                    <th className="px-4 py-3.5 text-right">Tạm giữ</th>
                    <th className="px-4 py-3.5">Diễn giải / Đơn hàng</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {transactionsQuery.isLoading ? (
                    <tr>
                      <td colSpan={7} className="px-4 py-10 text-center text-slate-400">
                        Đang tải sổ cái ví...
                      </td>
                    </tr>
                  ) : (transactionsQuery.data?.data.length ?? 0) === 0 ? (
                    <tr>
                      <td colSpan={7} className="px-4 py-10 text-center text-slate-500">
                        Không có bút toán sổ cái nào khớp bộ lọc.
                      </td>
                    </tr>
                  ) : (
                    transactionsQuery.data!.data.map((row) => {
                      const typeMeta = WALLET_TX_TYPE_META[row.type];
                      const amountColor =
                        row.amount > 0
                          ? 'text-emerald-700'
                          : row.amount < 0
                            ? 'text-rose-700'
                            : 'text-slate-700';
                      return (
                        <tr
                          key={row.id}
                          className="transition-colors hover:bg-slate-50/70"
                        >
                          <td className="whitespace-nowrap px-4 py-3.5 text-slate-500">
                            {formatDate(row.createdAt)}
                          </td>
                          <td className="px-4 py-3.5">
                            <p className="font-semibold text-slate-800">
                              {row.provider.displayName}
                            </p>
                            <p className="text-[11px] text-slate-500">
                              {row.provider.phone}
                            </p>
                          </td>
                          <td className="px-4 py-3.5">
                            <span
                              className={`inline-flex rounded-full border px-2.5 py-0.5 text-[11px] font-semibold ${
                                typeMeta?.className ??
                                'border-slate-200 bg-slate-100 text-slate-600'
                              }`}
                            >
                              {typeMeta?.label ?? row.type}
                            </span>
                          </td>
                          <td className={`whitespace-nowrap px-4 py-3.5 text-right font-bold ${amountColor}`}>
                            {formatSignedVnd(row.amount)}
                          </td>
                          <td className="whitespace-nowrap px-4 py-3.5 text-right text-slate-600">
                            <span>{formatCompactVnd(row.balanceBeforeAmount)}</span>
                            <span className="mx-1 text-slate-400">→</span>
                            <strong className="text-slate-900">
                              {formatCompactVnd(row.balanceAfterAmount)}
                            </strong>
                          </td>
                          <td className="whitespace-nowrap px-4 py-3.5 text-right text-slate-500">
                            {formatCompactVnd(row.heldAfterAmount)}
                          </td>
                          <td className="max-w-xs px-4 py-3.5">
                            <p className="line-clamp-2 text-slate-700">
                              {row.reason || '—'}
                            </p>
                            {row.order && (
                              <p className="mt-0.5 text-[11px] text-slate-400">
                                Đơn: {row.order.serviceName} (#{row.order.id.slice(0, 8)})
                              </p>
                            )}
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>

            <PaginationBar
              page={transactionsQuery.data?.meta.page ?? txPage}
              totalPages={transactionsQuery.data?.meta.totalPages ?? 1}
              total={transactionsQuery.data?.meta.total ?? 0}
              onPageChange={setTxPage}
            />
          </div>
        </div>
      )}

      {/* TAB 3: PROVIDER WALLETS */}
      {activeTab === 'wallets' && (
        <div className="space-y-4">
          <div className="flex flex-col justify-between gap-3 rounded-2xl border border-slate-200/80 bg-white p-4 shadow-xs sm:flex-row sm:items-center">
            <div className="relative w-full sm:max-w-md">
              <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
              <input
                type="text"
                value={walletSearch}
                onChange={(event) => {
                  setWalletSearch(event.target.value);
                  setWalletPage(1);
                }}
                placeholder="Tìm theo tên hoặc SĐT chuyên gia..."
                className="w-full rounded-xl border border-slate-200 py-2 pl-9 pr-3 text-xs text-slate-800 placeholder-slate-400 focus:border-[#0f766e] focus:outline-none"
              />
            </div>

            <label className="inline-flex cursor-pointer items-center gap-2 text-xs font-medium text-slate-700">
              <input
                type="checkbox"
                checked={lowBalanceOnly}
                onChange={(event) => {
                  setLowBalanceOnly(event.target.checked);
                  setWalletPage(1);
                }}
                className="h-4 w-4 rounded border-slate-300 text-[#0f766e] focus:ring-[#0f766e]"
              />
              <span>Chỉ xem ví số dư khả dụng thấp (≤ 100.000đ)</span>
            </label>
          </div>

          {walletsQuery.isError && (
            <div className="rounded-xl border border-rose-200 bg-rose-50 p-4 text-sm text-rose-700">
              {walletsQuery.error instanceof Error
                ? walletsQuery.error.message
                : 'Không thể tải danh sách ví đối tác.'}
            </div>
          )}

          <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-xs">
            <div className="overflow-x-auto">
              <table className="min-w-full divide-y divide-slate-200/80 text-left text-xs">
                <thead className="bg-slate-50/80 text-[11px] font-bold uppercase tracking-wider text-slate-500">
                  <tr>
                    <th className="px-4 py-3.5">Chuyên gia đối tác</th>
                    <th className="px-4 py-3.5 text-right">Tổng số dư</th>
                    <th className="px-4 py-3.5 text-right">Đang tạm giữ</th>
                    <th className="px-4 py-3.5 text-right">Số dư khả dụng</th>
                    <th className="px-4 py-3.5 text-center">Giao dịch</th>
                    <th className="px-4 py-3.5">Cập nhật</th>
                    <th className="px-4 py-3.5 text-right">Thao tác</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {walletsQuery.isLoading ? (
                    <tr>
                      <td colSpan={7} className="px-4 py-10 text-center text-slate-400">
                        Đang tải danh sách ví đối tác...
                      </td>
                    </tr>
                  ) : (walletsQuery.data?.data.length ?? 0) === 0 ? (
                    <tr>
                      <td colSpan={7} className="px-4 py-10 text-center text-slate-500">
                        Không có ví đối tác nào khớp bộ lọc.
                      </td>
                    </tr>
                  ) : (
                    walletsQuery.data!.data.map((row) => (
                      <tr
                        key={row.id}
                        className="transition-colors hover:bg-slate-50/70"
                      >
                        <td className="px-4 py-3.5">
                          <p className="font-semibold text-slate-900">
                            {row.provider.displayName}
                          </p>
                          <p className="mt-0.5 text-[11px] text-slate-500">
                            {row.provider.phone} · {row.provider.status}
                          </p>
                        </td>
                        <td className="whitespace-nowrap px-4 py-3.5 text-right font-semibold text-slate-800">
                          {formatCompactVnd(row.balanceAmount)}
                        </td>
                        <td className="whitespace-nowrap px-4 py-3.5 text-right text-amber-700">
                          {formatCompactVnd(row.heldAmount)}
                        </td>
                        <td className="whitespace-nowrap px-4 py-3.5 text-right">
                          <span
                            className={`font-bold ${
                              row.isLowBalance ? 'text-rose-600' : 'text-[#0f766e]'
                            }`}
                          >
                            {formatCompactVnd(row.availableAmount)}
                          </span>
                          {row.isLowBalance && (
                            <span className="ml-1.5 rounded bg-rose-50 px-1.5 py-0.5 text-[10px] font-semibold text-rose-600">
                              Thấp
                            </span>
                          )}
                        </td>
                        <td className="px-4 py-3.5 text-center text-slate-500">
                          {row.topUpCount} nạp · {row.transactionCount} bút toán
                        </td>
                        <td className="whitespace-nowrap px-4 py-3.5 text-slate-500">
                          {formatDate(row.updatedAt)}
                        </td>
                        <td className="px-4 py-3.5 text-right">
                          <div className="inline-flex items-center gap-1.5">
                            <button
                              type="button"
                              onClick={() =>
                                openWalletLedger(
                                  row.id,
                                  `${row.provider.displayName} (${row.provider.phone})`,
                                )
                              }
                              className="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 text-[11px] font-semibold text-slate-700 hover:bg-slate-50"
                            >
                              <BookOpen className="h-3.5 w-3.5 text-slate-500" />
                              Sổ cái
                            </button>
                            {canManage && (
                              <button
                                type="button"
                                onClick={() => setAdjustingWallet(row)}
                                className="inline-flex items-center gap-1 rounded-lg border border-teal-200 bg-teal-50 px-2.5 py-1.5 text-[11px] font-semibold text-[#0f766e] hover:bg-teal-100"
                              >
                                <SlidersHorizontal className="h-3.5 w-3.5" />
                                Điều chỉnh
                              </button>
                            )}
                          </div>
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>

            <PaginationBar
              page={walletsQuery.data?.meta.page ?? walletPage}
              totalPages={walletsQuery.data?.meta.totalPages ?? 1}
              total={walletsQuery.data?.meta.total ?? 0}
              onPageChange={setWalletPage}
            />
          </div>
        </div>
      )}

      {/* Modals */}
      <TopUpDetailModal
        topUpId={detailTopUpId}
        sepayEnabled={sepayEnabled}
        canManage={canManage}
        isReconciling={reconcileMutation.isPending}
        onReconcile={(id) => void handleReconcile(id)}
        onViewWalletLedger={openWalletLedger}
        onClose={() => setDetailTopUpId(null)}
      />

      <WalletAdjustmentModal
        key={adjustingWallet?.id ?? 'closed'}
        wallet={adjustingWallet}
        isSubmitting={adjustMutation.isPending}
        onSubmit={handleAdjustSubmit}
        onClose={() => setAdjustingWallet(null)}
      />
    </div>
  );
}

function PaginationBar({
  page,
  totalPages,
  total,
  onPageChange,
}: {
  page: number;
  totalPages: number;
  total: number;
  onPageChange: (nextPage: number) => void;
}) {
  return (
    <div className="flex items-center justify-between border-t border-slate-100 bg-slate-50/60 px-4 py-3 text-xs text-slate-500">
      <span>
        Tổng <strong className="text-slate-700">{total.toLocaleString('vi-VN')}</strong> bản ghi · Trang{' '}
        <strong className="text-slate-700">{page}</strong> / {totalPages}
      </span>
      <div className="inline-flex items-center gap-1.5">
        <button
          type="button"
          disabled={page <= 1}
          onClick={() => onPageChange(page - 1)}
          className="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 font-semibold text-slate-600 transition-colors hover:bg-slate-50 disabled:opacity-40"
        >
          <ChevronLeft className="h-3.5 w-3.5" />
          Trước
        </button>
        <button
          type="button"
          disabled={page >= totalPages}
          onClick={() => onPageChange(page + 1)}
          className="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2.5 py-1.5 font-semibold text-slate-600 transition-colors hover:bg-slate-50 disabled:opacity-40"
        >
          Sau
          <ChevronRight className="h-3.5 w-3.5" />
        </button>
      </div>
    </div>
  );
}
