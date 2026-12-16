import type { DashboardAnalyticsData } from '../../../types/dashboard-analytics.types';
import { OrderStatusDonutChart } from './OrderStatusDonutChart';
import { RevenueTrendChart } from './RevenueTrendChart';
import { TopCategoriesBarChart } from './TopCategoriesBarChart';
import { UserGrowthChart } from './UserGrowthChart';

interface DashboardChartsProps {
  data: DashboardAnalyticsData;
  isLoading: boolean;
}

export function DashboardCharts({ data, isLoading }: DashboardChartsProps) {
  return (
    <>
      <div className="grid grid-cols-1 gap-6 lg:grid-cols-12">
        <div className="lg:col-span-8">
          <RevenueTrendChart data={data.revenueTrend} isLoading={isLoading} />
        </div>
        <div className="lg:col-span-4">
          <OrderStatusDonutChart data={data.statusDistribution} isLoading={isLoading} />
        </div>
      </div>

      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        <TopCategoriesBarChart data={data.categoryBreakdown} isLoading={isLoading} />
        <UserGrowthChart data={data.growthTrend} isLoading={isLoading} />
      </div>
    </>
  );
}
