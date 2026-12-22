import { useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { apiRequest } from "../../../../../lib/api-client";
import { formatDate } from "../../../../../lib/formatters";

interface Incident {
  id: string;
  invoiceNumber: string | null;
  reasonCode: string;
  status: string;
  updatedAt: string;
  createdAt: string;
  externalTransactionId: string | null;
  reportedAmount: number | null;
  userNote: string | null;
  resolutionCode: string | null;
  resolutionNote: string | null;
  topUpId: string | null;
  topUp?: {
    status: string;
    amount: number;
    lastReconcileOutcome: string | null;
  } | null;
  events?: { action: string; createdAt: string }[];
  ledgerEntry?: { id: string; amount: number; createdAt: string } | null;
}
const states: Record<string, string> = {
  OPEN: "Chờ tiếp nhận",
  IN_REVIEW: "Đang xử lý",
  RESOLVED: "Đã xử lý",
  REJECTED: "Chưa xác minh được",
};
const reasons: Record<string, string> = {
  USER_REPORTED_MISSING_CREDIT: "Thợ báo chưa nhận tiền",
  UNKNOWN_INVOICE: "Không khớp mã nạp",
  SECOND_PAYMENT: "Thanh toán lần hai",
  BALANCE_LIMIT: "Vượt giới hạn số dư",
  PAID_AFTER_FAILURE: "Thanh toán sau khi thất bại",
  RECONCILIATION_MISMATCH: "Đối soát không khớp",
  TRANSACTION_ALREADY_CLAIMED: "Mã giao dịch đã sử dụng",
  CONFLICTING_VOID: "Hủy giao dịch mâu thuẫn",
  LEGACY_REVIEW: "Hồ sơ cần đối soát từ phiên bản cũ",
};
const button =
  "rounded-lg border border-slate-200 px-3 py-2 text-sm font-medium hover:bg-slate-50 disabled:opacity-50";

export function PaymentIncidentsPanel({ canManage }: { canManage: boolean }) {
  const client = useQueryClient();
  const [page, setPage] = useState(1);
  const [status, setStatus] = useState("");
  const [search, setSearch] = useState("");
  const [reasonCode, setReasonCode] = useState("");
  const [selected, setSelected] = useState<string | null>(null);
  const [reason, setReason] = useState("");
  const [resolution, setResolution] = useState("UNVERIFIED");
  const [message, setMessage] = useState("");
  const params = new URLSearchParams({
    page: String(page),
    limit: "20",
    ...(status ? { status } : {}),
    ...(search.trim() ? { search: search.trim() } : {}),
    ...(reasonCode ? { reasonCode } : {}),
  });
  const list = useQuery({
    queryKey: ["admin-payments", "incidents", params.toString()],
    queryFn: ({ signal }) =>
      apiRequest<{ data: Incident[]; meta: { totalPages: number } }>(
        `/admin/payments/incidents?${params}`,
        { signal },
      ),
    refetchInterval: 15000,
  });
  const detail = useQuery({
    queryKey: ["admin-payments", "incident", selected],
    enabled: !!selected,
    queryFn: ({ signal }) =>
      apiRequest<{ data: Incident }>(`/admin/payments/incidents/${selected}`, {
        signal,
      }),
    refetchInterval: 10000,
  });
  const row = detail.data?.data;
  const action = useMutation({
    mutationFn: ({
      path,
      body,
    }: {
      path: string;
      body?: Record<string, string>;
    }) =>
      apiRequest<{ message?: string; reconcileStatus?: string }>(
        `/admin/payments/incidents/${selected}/${path}`,
        { method: "POST", ...(body ? { body: JSON.stringify(body) } : {}) },
      ),
    onSuccess: (result) => {
      setMessage(
        result.reconcileStatus
          ? `Kết quả: ${result.reconcileStatus}`
          : (result.message ?? "Đã cập nhật hồ sơ."),
      );
      void client.invalidateQueries({ queryKey: ["admin-payments"] });
    },
    onError: (err) =>
      setMessage(
        err instanceof Error ? err.message : "Không thể xử lý yêu cầu.",
      ),
  });
  const isOpen = row?.status === "OPEN" || row?.status === "IN_REVIEW";
  return (
    <section className="space-y-4 rounded-2xl border border-slate-200 bg-white p-4">
      <div className="flex flex-wrap gap-2">
        <input
          aria-label="Tìm hồ sơ"
          className="rounded-lg border border-slate-200 p-2 text-sm"
          placeholder="Mã nạp, mã giao dịch, tên thợ"
          value={search}
          onChange={(e) => {
            setSearch(e.target.value);
            setPage(1);
          }}
        />
        <select
          aria-label="Trạng thái"
          className={button}
          value={status}
          onChange={(e) => {
            setStatus(e.target.value);
            setPage(1);
          }}
        >
          <option value="">Mọi trạng thái</option>
          {Object.entries(states).map(([key, label]) => (
            <option key={key} value={key}>
              {label}
            </option>
          ))}
        </select>
        <select
          aria-label="Loại sự cố"
          className={button}
          value={reasonCode}
          onChange={(e) => {
            setReasonCode(e.target.value);
            setPage(1);
          }}
        >
          <option value="">Mọi loại sự cố</option>
          {Object.entries(reasons).map(([key, label]) => (
            <option key={key} value={key}>
              {label}
            </option>
          ))}
        </select>
        <button
          className={button}
          onClick={() => {
            void list.refetch();
            void detail.refetch();
          }}
        >
          Làm mới
        </button>
      </div>
      {list.isLoading ? (
        <p>Đang tải hồ sơ…</p>
      ) : list.isError ? (
        <p className="text-red-700">Không thể tải hồ sơ. Vui lòng thử lại.</p>
      ) : (
        <div className="overflow-auto">
          <table className="w-full text-left text-sm">
            <thead className="border-b text-slate-500">
              <tr>
                <th className="p-2">Mã nạp</th>
                <th>Sự cố</th>
                <th>Trạng thái</th>
                <th>Thời gian</th>
                <th />
              </tr>
            </thead>
            <tbody>
              {list.data?.data.map((item) => (
                <tr key={item.id} className="border-b">
                  <td className="p-2 font-mono">
                    {item.invoiceNumber ?? "Chưa xác định"}
                  </td>
                  <td>{reasons[item.reasonCode] ?? item.reasonCode}</td>
                  <td>{states[item.status] ?? item.status}</td>
                  <td>{formatDate(item.createdAt)}</td>
                  <td>
                    <button
                      className={button}
                      onClick={() => {
                        setSelected(item.id);
                        setReason("");
                        setMessage("");
                        setResolution("UNVERIFIED");
                      }}
                    >
                      Chi tiết
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {!list.data?.data.length && (
            <p className="p-4 text-slate-500">Không có hồ sơ.</p>
          )}
        </div>
      )}
      <div className="flex items-center gap-3">
        <button
          className={button}
          disabled={page <= 1}
          onClick={() => setPage((p) => p - 1)}
        >
          Trước
        </button>
        <span>
          Trang {page}/{list.data?.meta.totalPages ?? 1}
        </span>
        <button
          className={button}
          disabled={page >= (list.data?.meta.totalPages ?? 1)}
          onClick={() => setPage((p) => p + 1)}
        >
          Sau
        </button>
      </div>
      {selected && (
        <div className="rounded-xl border border-slate-200 bg-slate-50 p-4 space-y-3">
          <div className="flex justify-between">
            <h2 className="font-bold">Chi tiết hồ sơ</h2>
            <button
              className={button}
              disabled={action.isPending}
              onClick={() => setSelected(null)}
            >
              Đóng
            </button>
          </div>
          {detail.isError ? (
            <p>Không thể tải chi tiết.</p>
          ) : !row ? (
            <p>Đang tải…</p>
          ) : (
            <>
              <dl className="grid gap-2 text-sm">
                <div>
                  Mã hồ sơ:{" "}
                  <span className="font-mono break-all">{row.id}</span>
                </div>
                <div>Loại: {reasons[row.reasonCode] ?? row.reasonCode}</div>
                <div>Trạng thái: {states[row.status]}</div>
                <div>
                  Giao dịch: {row.externalTransactionId ?? "Chưa xác định"}
                </div>
                <div>
                  Yêu cầu nạp: {row.topUp?.status ?? "Không tìm thấy"} ·{" "}
                  {row.topUp?.amount?.toLocaleString("vi-VN") ?? "—"} đ
                </div>
                <div>
                  Kết quả đối soát:{" "}
                  {row.topUp?.lastReconcileOutcome ?? "Chưa có"}
                </div>
                <div>Số tiền báo cáo: {row.reportedAmount?.toLocaleString('vi-VN') ?? '—'} đ</div>
                <div>Bút toán nạp gốc: {row.ledgerEntry ? `${row.ledgerEntry.amount.toLocaleString('vi-VN')} đ · ${formatDate(row.ledgerEntry.createdAt)}` : 'Chưa tìm thấy'}</div>
                <div>Ghi chú: {row.userNote ?? "—"}</div>
                {row.resolutionCode && (
                  <div>
                    Kết quả xử lý: {row.resolutionCode} — {row.resolutionNote}
                  </div>
                )}
              </dl>
              {row.events?.map((e, i) => (
                <p key={i} className="text-xs text-slate-500">
                  {formatDate(e.createdAt)} · {e.action}
                </p>
              ))}
              {row.status === "OPEN" && (
                <button
                  className={button}
                  disabled={action.isPending}
                  onClick={() => action.mutate({ path: "claim" })}
                >
                  Tiếp nhận
                </button>
              )}
              {canManage && isOpen && (
                <div className="space-y-2">
                  <button
                    className={button}
                    disabled={action.isPending || !row.topUpId}
                    onClick={() => action.mutate({ path: "reconcile" })}
                  >
                    Đối soát SePay
                  </button>
                  <p className="text-sm">
                    Chỉ xác nhận kết quả có chứng cứ. Không cộng tiền hoặc hoàn
                    tiền thủ công từ hồ sơ này.
                  </p>
                  <select
                    className={button}
                    value={resolution}
                    onChange={(e) => setResolution(e.target.value)}
                  >
                    <option value="UNVERIFIED">Không xác minh được</option>
                    <option
                      value="CREDITED"
                      disabled={row.topUp?.status !== "SUCCEEDED" || !row.ledgerEntry || row.topUp.amount !== row.ledgerEntry.amount || !['BALANCE_LIMIT','USER_REPORTED_MISSING_CREDIT'].includes(row.reasonCode)}
                    >
                      Đã ghi sổ
                    </option>
                    <option value="REFUND_CONFIRMED">
                      Đã xác nhận hoàn tiền bên ngoài
                    </option>
                  </select>
                  <textarea
                    className="block w-full rounded-lg border p-2 text-sm"
                    value={reason}
                    maxLength={500}
                    onChange={(e) => setReason(e.target.value)}
                    placeholder="Lý do và bằng chứng / mã tham chiếu"
                  />
                  <button
                    className={button}
                    disabled={action.isPending || reason.trim().length < 10}
                    onClick={() =>
                      action.mutate({
                        path: "resolve",
                        body: {
                          resolutionCode: resolution,
                          reason,
                          expectedUpdatedAt: row.updatedAt,
                        },
                      })
                    }
                  >
                    Xác nhận xử lý
                  </button>
                </div>
              )}
            </>
          )}
          {message && (
            <p role="status" className="text-sm font-medium">
              {message}
            </p>
          )}
        </div>
      )}
    </section>
  );
}
