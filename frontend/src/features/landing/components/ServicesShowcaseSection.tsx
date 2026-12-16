import { useMemo, useState } from 'react';
import { Award, Clock, Sparkles } from 'lucide-react';
import { LambeIcon } from '../../../components/ui/LambeIcon';
import { formatVnd } from '../../../lib/formatters';
import { filterPublicServices } from '../data/fallback-catalog';
import { usePublicCatalog } from '../hooks/usePublicCatalog';
import type { PublicService, TargetAudience } from '../types/public-catalog.types';
import { ServicePreviewModal } from './ServicePreviewModal';

interface ServicesShowcaseSectionProps {
  onOpenDownload: (source?: 'customer' | 'provider') => void;
}

const AUDIENCE_FILTERS: Array<{ value: TargetAudience; label: string }> = [
  { value: 'ALL', label: 'Tất cả đối tượng' },
  { value: 'FEMALE', label: 'Nữ' },
  { value: 'MALE', label: 'Nam' },
];

export function ServicesShowcaseSection({ onOpenDownload }: ServicesShowcaseSectionProps) {
  const { categories, services, isLoading, isLiveData } = usePublicCatalog();
  const [selectedCategory, setSelectedCategory] = useState<string>('ALL');
  const [selectedAudience, setSelectedAudience] = useState<TargetAudience>('ALL');
  const [previewService, setPreviewService] = useState<PublicService | null>(null);

  const visibleServices = useMemo(
    () =>
      filterPublicServices(services, {
        categorySlug: selectedCategory,
        audience: selectedAudience,
      }).slice(0, 8),
    [services, selectedCategory, selectedAudience],
  );

  return (
    <section id="dich-vu" className="scroll-mt-20 py-16 sm:py-24">
      <div className="landing-container">
        {/* Section Heading */}
        <div className="flex flex-col justify-between gap-6 lg:flex-row lg:items-end">
          <div className="max-w-2xl">
            <span className="inline-flex items-center gap-1.5 rounded-full bg-brand-50 px-3 py-1 text-xs font-bold uppercase tracking-wider text-primary">
              <Sparkles className="h-3.5 w-3.5" />
              <span>Danh mục chuẩn hóa &amp; giá duyệt sẵn</span>
            </span>
            <h2 className="mt-3 text-3xl font-extrabold tracking-tight text-on-surface sm:text-4xl">
              Khám phá dịch vụ làm đẹp tận nơi
            </h2>
            <p className="mt-3 text-sm leading-relaxed text-slate-600 sm:text-base">
              Mọi danh mục và khung giá trên Lambe đều được kiểm duyệt trước khi công khai,
              giúp bạn dễ dàng so sánh thời lượng, tiêu chuẩn chứng chỉ và chi phí ngay từ đầu.
            </p>
          </div>

          {/* Audience Pills */}
          <div className="flex flex-wrap items-center gap-2">
            {AUDIENCE_FILTERS.map((item) => {
              const active = selectedAudience === item.value;
              return (
                <button
                  key={item.value}
                  type="button"
                  onClick={() => setSelectedAudience(item.value)}
                  className={`rounded-full px-4 py-2 text-xs font-semibold transition-all ${
                    active
                      ? 'bg-on-surface text-white shadow-sm'
                      : 'border border-slate-200 bg-white text-slate-600 hover:border-primary/40 hover:text-primary'
                  }`}
                >
                  {item.label}
                </button>
              );
            })}
          </div>
        </div>

        {/* Category Filter Tabs */}
        <div className="mt-8 flex items-center gap-2.5 overflow-x-auto pb-2 md:flex-wrap md:overflow-visible md:pb-0">
          <button
            type="button"
            onClick={() => setSelectedCategory('ALL')}
            className={`shrink-0 rounded-2xl px-4 py-2.5 text-xs font-bold transition-all sm:text-sm ${
              selectedCategory === 'ALL'
                ? 'bg-primary text-white shadow-elevated'
                : 'border border-surface-variant/70 bg-white text-slate-700 hover:border-primary/40 hover:text-primary'
            }`}
          >
            Tất cả danh mục
          </button>

          {categories.slice(0, 8).map((category) => {
            const active = selectedCategory === category.slug;
            return (
              <button
                key={category.id}
                type="button"
                onClick={() => setSelectedCategory(category.slug)}
                className={`inline-flex shrink-0 items-center gap-2 rounded-2xl px-4 py-2.5 text-xs font-bold transition-all sm:text-sm ${
                  active
                    ? 'bg-primary text-white shadow-elevated'
                    : 'border border-surface-variant/70 bg-white text-slate-700 hover:border-primary/40 hover:text-primary'
                }`}
              >
                <span
                  className={`flex h-6 w-6 items-center justify-center rounded-lg ${
                    active ? 'bg-white/15 text-white' : 'bg-brand-50 text-primary'
                  }`}
                >
                  <LambeIcon nameOrUrl={category.iconUrl} className="h-3.5 w-3.5" />
                </span>
                <span>{category.name}</span>
              </button>
            );
          })}
        </div>

        {/* Services Grid */}
        {isLoading ? (
          <div className="mt-8 grid gap-5 sm:grid-cols-2 lg:grid-cols-4">
            {Array.from({ length: 4 }).map((_, idx) => (
              <div
                key={idx}
                className="h-60 animate-pulse rounded-2xl border border-surface-variant/50 bg-white p-5"
              >
                <div className="h-12 w-12 rounded-2xl bg-slate-100" />
                <div className="mt-4 h-4 w-3/4 rounded bg-slate-100" />
                <div className="mt-2 h-3 w-full rounded bg-slate-100" />
                <div className="mt-2 h-3 w-2/3 rounded bg-slate-100" />
              </div>
            ))}
          </div>
        ) : visibleServices.length === 0 ? (
          <div className="mt-8 rounded-3xl border border-dashed border-slate-300 bg-white p-10 text-center">
            <p className="text-sm font-semibold text-on-surface">
              Chưa có dịch vụ khớp bộ lọc hiện tại.
            </p>
            <button
              type="button"
              onClick={() => {
                setSelectedCategory('ALL');
                setSelectedAudience('ALL');
              }}
              className="mt-3 rounded-full bg-brand-50 px-4 py-2 text-xs font-bold text-primary hover:bg-brand-100"
            >
              Xem tất cả dịch vụ
            </button>
          </div>
        ) : (
          <div className="mt-8 grid gap-5 sm:grid-cols-2 lg:grid-cols-4">
            {visibleServices.map((service) => (
              <article
                key={service.id}
                className="landing-card group flex flex-col justify-between p-5 hover:-translate-y-1 hover:border-brand-200 hover:shadow-elevated"
              >
                <div>
                  <div className="flex items-start justify-between gap-3">
                    <div className="flex h-12 w-12 items-center justify-center rounded-2xl border border-brand-100 bg-brand-50 text-primary transition-colors group-hover:bg-primary group-hover:text-white">
                      <LambeIcon nameOrUrl={service.iconUrl} className="h-6 w-6" />
                    </div>
                    {service.requiresCertificate && (
                      <span className="inline-flex items-center gap-1 rounded-full bg-secondary-fixed/70 px-2.5 py-1 text-[10px] font-bold text-on-secondary-fixed-variant">
                        <Award className="h-3 w-3" />
                        Chứng chỉ
                      </span>
                    )}
                  </div>

                  <p className="mt-4 text-[11px] font-semibold uppercase tracking-wide text-primary-container">
                    {service.category.name}
                  </p>
                  <h3 className="mt-1 line-clamp-2 text-base font-bold text-on-surface">
                    {service.name}
                  </h3>
                  <p className="mt-2 line-clamp-2 text-xs leading-relaxed text-slate-600">
                    {service.description ||
                      'Thực hiện tận nơi bởi chuyên gia cá nhân đã được kiểm duyệt hồ sơ và tay nghề.'}
                  </p>
                </div>

                <div className="mt-5 border-t border-slate-100 pt-4">
                  <div className="flex items-baseline justify-between gap-2">
                    <div>
                      <span className="block text-[10px] font-medium text-slate-400">
                        Giá tham khảo từ
                      </span>
                      <span className="text-base font-extrabold text-primary">
                        {formatVnd(service.minPriceAmount)}
                      </span>
                    </div>
                    {service.defaultDurationMinutes && (
                      <span className="inline-flex items-center gap-1 rounded-full bg-surface px-2.5 py-1 text-[11px] font-semibold text-slate-600">
                        <Clock className="h-3 w-3 text-slate-400" />
                        {service.defaultDurationMinutes} phút
                      </span>
                    )}
                  </div>

                  <button
                    type="button"
                    onClick={() => setPreviewService(service)}
                    className="mt-4 w-full rounded-xl border border-brand-100 bg-brand-50/70 py-2 text-xs font-bold text-primary transition-colors hover:bg-primary hover:text-white"
                  >
                    Xem tiêu chuẩn &amp; chi tiết
                  </button>
                </div>
              </article>
            ))}
          </div>
        )}

        <div className="mt-8 flex flex-col items-center justify-between gap-3 rounded-2xl border border-surface-variant/60 bg-white px-5 py-4 sm:flex-row">
          <div className="flex items-center gap-2.5 text-xs text-slate-600">
            <span
              className={`h-2 w-2 rounded-full ${
                isLiveData ? 'bg-emerald-500' : 'bg-primary-container'
              }`}
            />
            <span>
              {isLiveData
                ? 'Đang đồng bộ trực tiếp từ hệ thống danh mục Lambe.'
                : 'Danh mục tiêu biểu chuẩn hóa của Lambe — xem đầy đủ giá từng chuyên gia trên ứng dụng.'}
            </span>
          </div>
          <button
            type="button"
            onClick={() => onOpenDownload('customer')}
            className="text-xs font-bold text-primary hover:text-primary-container"
          >
            Tải ứng dụng để tìm chuyên gia gần bạn →
          </button>
        </div>
      </div>

      <ServicePreviewModal
        service={previewService}
        onClose={() => setPreviewService(null)}
        onBookInApp={() => onOpenDownload('customer')}
      />
    </section>
  );
}
