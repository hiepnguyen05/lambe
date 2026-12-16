import { Module } from '@nestjs/common';
import { ObservabilityMetricsModule } from '../../observability/observability-metrics.module';
import { ObservabilityMetrics } from '../../observability/observability-metrics.service';
import { PrismaService } from './prisma.service';

@Module({
  imports: [ObservabilityMetricsModule],
  providers: [
    {
      provide: PrismaService,
      inject: [ObservabilityMetrics],
      useFactory: (metrics: ObservabilityMetrics) => {
        const enableQueryEvents =
          process.env.PRISMA_QUERY_METRICS === 'true' ||
          process.env.NODE_ENV === 'development';
        return new PrismaService(
          {},
          enableQueryEvents
            ? (duration) => metrics.recordPostgresQuery(duration)
            : undefined,
        );
      },
    },
  ],
  exports: [PrismaService],
})
export class PostgresModule {}
