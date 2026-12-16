import { lazy, Suspense, useState } from 'react';
import { canAccessFeature } from '../../auth/admin-permissions';
import { useAdminAuth } from '../../hooks/auth/useAdminAuth';
import { useDashboardAnalytics } from '../../hooks/operations/useDashboardAnalytics';
import type { DashboardPeriod } from '../../types/dashboard-analytics.types';
import { DashboardFilterBar } from './components/DashboardFilterBar';
import { DashboardKpiCards } from './components/DashboardKpiCards';
import { OperationalAlertsTable } from './components/OperationalAlertsTable';

const DashboardCharts = lazy(() =>
  import('./components/DashboardCharts').then((m) => ({ default: m.DashboardCharts }))
);

function csvCell(value: string | number | null | undefined): string {
  const raw = String(value ?? '');
  const safe = /^[=+\-@\t\r]/.test(raw) ? `'${raw}` : raw;
  return /[",\r\n]/.test(safe) ? `"${safe.replace(/"/g, '""')}"` : safe;
}

function ChartsFallback() {
  return (
    <div className="grid grid-cols-1 gap-6 lg:grid-cols-12">
      <div className="h-80 animate-pulse rounded-2xl border border-slate-200 bg-white lg:col-span-8" />
      <div className="h-80 animate-pulse rounded-2xl border border-slate-200 bg-white lg:col-span-4" />
    </div>
  );
}

export function AdminDashboard() {
  const { account } = useAdminAuth();
  const roles = account?.roles;
  const [period, setPeriod] = useState<DashboardPeriod>('7d');

  const canReadOrders = canAccessFeature(roles, 'orders');
  const canReadAlerts = canAccessFeature(roles, 'orderAlerts');

  const { data, isLoading, isError, refetch } = useDashboardAnalytics(period, canReadOrders);

  const handleExportCsv = () => {
    const kpis = data.kpis;
    const csvContent = [
      'Chỉ số,Giá trị',
      `${csvCell('Tổng doanh thu (GMV)')},${csvCell(kpis.gmv)}`,
      `${csvCell('Tổng đơn đặt lịch')},${csvCell(kpis.totalBookings)}`,
      `${csvCell('Tỷ lệ hoàn thành')},${csvCell(`${kpis.completionRate}%`)}`,
      `${csvCell('Đối tác hoạt động')},${csvCell(kpis.activeProviders)}`,
      `${csvCell('Cảnh báo khẩn cấp')},${csvCell(kpis.urgentAlertsCount)}`,
      '',
      'Ngày,Doanh thu (VND),Lượng đơn',
      ...data.revenueTrend.map((p) => `${csvCell(p.date)},${csvCell(p.revenue)},${csvCell(p.orders)}`),
      '',
      'Trạng thái,Số lượng,Tỷ lệ (%)',
      ...data.statusDistribution.map((s) => `${csvCell(s.label)},${csvCell(s.count)},${csvCell(`${s.percentage}%`)}`),
    ].join('\n');

    const blob = new Blob([`\uFEFF${csvContent}`], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.setAttribute('href', url);
    link.setAttribute('download', `lambe-analytics-report-${period}.csv`);
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    URL.revokeObjectURL(url);
  };

  return (
    <div className="space-y-6 pb-12">
      {/* Page Header */}
      <div className="flex flex-col gap-1">
        <h1 className="text-2xl font-black tracking-tight text-slate-900">Tổng quan hệ thống</h1>
        <p className="text-sm text-slate-500">
          Chỉ số hiệu suất kinh doanh, luồng vận hành dịch vụ và cảnh báo thời gian thực của nền tảng Lambe.
        </p>
      </div>

      {canReadOrders ? (
        <>
          {/* Filter & Control Bar */}
          <DashboardFilterBar
            period={period}
            onPeriodChange={setPeriod}
            onRefresh={refetch}
            isLoading={isLoading}
            onExportCsv={handleExportCsv}
          />

          {/* Warning message if query fails */}
          {isError && (
            <div className="rounded-2xl border border-amber-200 bg-amber-50 px-4 py-3 text-sm text-amber-800">
              Một phần dữ liệu thống kê chưa tải được. Hệ thống đang hiển thị dữ liệu cục bộ mới nhất.
            </div>
          )}

          {/* Top 5 KPI Metrics */}
          <DashboardKpiCards kpis={data.kpis} isLoading={isLoading} />

          {/* Lazy-loaded Recharts bundle so non-order roles never download vendor-charts */}
          <Suspense fallback={<ChartsFallback />}>
            <DashboardCharts data={data} isLoading={isLoading} />
          </Suspense>
        </>
      ) : (
        <div className="rounded-2xl border border-slate-200 bg-white px-5 py-4 text-sm text-slate-600 shadow-xs">
          Tài khoản hiện tại được phân quyền kiểm duyệt chuyên biệt. Vui lòng chọn chức năng phù hợp ở thanh điều hướng bên trái.
        </div>
      )}

      {/* Operational Alerts & Incident Queue */}
      {canReadAlerts && (
        <OperationalAlertsTable alerts={data.recentAlerts} isLoading={isLoading} />
      )}

    </div>
  );
}
