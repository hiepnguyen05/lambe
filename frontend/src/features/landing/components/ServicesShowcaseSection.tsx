import { useMemo, useState } from 'react';
import { Award, Clock } from 'lucide-react';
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
  { value: 'ALL', label: 'Tất cả' },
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
    <section id="dich-vu" className="scroll-mt-16 bg-slate-50 py-16 sm:py-20">
      <div className="landing-container">
        {/* Heading + Audience segmented filter */}
        <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
          <div className="max-w-2xl">
            <p className="text-xs font-bold uppercase tracking-wider text-[#0f766e]">
              Danh mục dịch vụ
            </p>
            <h2 className="mt-1.5 text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl">
              Bảng dịch vụ chuẩn hóa và khung giá minh bạch
            </h2>
            <p className="mt-2 text-sm text-slate-500">
              Mọi dịch vụ và mức giá đều được kiểm duyệt trước khi công khai trên ứng dụng.
            </p>
          </div>

          <div className="inline-flex w-fit rounded-xl border border-slate-200 bg-white p-1 shadow-xs">
            {AUDIENCE_FILTERS.map((item) => {
              const active = selectedAudience === item.value;
              return (
                <button
                  key={item.value}
                  type="button"
                  onClick={() => setSelectedAudience(item.value)}
                  className={`rounded-lg px-3.5 py-1.5 text-xs font-semibold transition-colors ${
                    active
                      ? 'bg-[#0f766e] text-white'
                      : 'text-slate-600 hover:text-slate-900'
                  }`}
                >
                  {item.label}
                </button>
              );
            })}
          </div>
        </div>

        {/* Category Filter Bar */}
        <div className="mt-6 flex items-center gap-2 overflow-x-auto pb-2 md:flex-wrap md:overflow-visible md:pb-0">
          <button
            type="button"
            onClick={() => setSelectedCategory('ALL')}
            className={`shrink-0 rounded-xl border px-3.5 py-2 text-xs font-semibold transition-colors ${
              selectedCategory === 'ALL'
                ? 'border-[#0f766e] bg-[#0f766e] text-white shadow-xs'
                : 'border-slate-200 bg-white text-slate-600 hover:border-slate-300 hover:text-slate-900'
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
                className={`inline-flex shrink-0 items-center gap-2 rounded-xl border px-3.5 py-2 text-xs font-semibold transition-colors ${
                  active
                    ? 'border-[#0f766e] bg-[#0f766e] text-white shadow-xs'
                    : 'border-slate-200 bg-white text-slate-600 hover:border-slate-300 hover:text-slate-900'
                }`}
              >
                <LambeIcon
                  nameOrUrl={category.iconUrl}
                  className={`h-3.5 w-3.5 ${active ? 'text-teal-100' : 'text-[#0f766e]'}`}
                />
                <span>{category.name}</span>
              </button>
            );
          })}
        </div>

        {/* Service Cards */}
        {isLoading ? (
          <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {Array.from({ length: 4 }).map((_, idx) => (
              <div
                key={idx}
                className="h-56 animate-pulse rounded-2xl border border-slate-200 bg-white p-5"
              >
                <div className="h-10 w-10 rounded-xl bg-slate-100" />
                <div className="mt-4 h-4 w-3/4 rounded bg-slate-100" />
                <div className="mt-2 h-3 w-full rounded bg-slate-100" />
                <div className="mt-2 h-3 w-2/3 rounded bg-slate-100" />
              </div>
            ))}
          </div>
        ) : visibleServices.length === 0 ? (
          <div className="mt-6 rounded-2xl border border-slate-200 bg-white p-10 text-center">
            <p className="text-sm font-semibold text-slate-800">
              Không tìm thấy dịch vụ phù hợp với bộ lọc đã chọn.
            </p>
            <button
              type="button"
              onClick={() => {
                setSelectedCategory('ALL');
                setSelectedAudience('ALL');
              }}
              className="mt-3 rounded-xl border border-slate-200 bg-slate-50 px-4 py-2 text-xs font-semibold text-slate-700 hover:bg-slate-100"
            >
              Đặt lại bộ lọc
            </button>
          </div>
        ) : (
          <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {visibleServices.map((service) => (
              <article
                key={service.id}
                className="flex flex-col justify-between rounded-2xl border border-slate-200/80 bg-white p-5 shadow-xs transition-all hover:border-teal-600/40 hover:shadow-md"
              >
                <div>
                  <div className="flex items-start justify-between gap-2">
                    <div className="flex h-10 w-10 items-center justify-center rounded-xl border border-teal-100 bg-teal-50 text-[#0f766e]">
                      <LambeIcon nameOrUrl={service.iconUrl} className="h-5 w-5" />
                    </div>
                    {service.requiresCertificate && (
                      <span className="inline-flex items-center gap-1 rounded-md border border-slate-200 bg-slate-50 px-2 py-0.5 text-[11px] font-medium text-slate-600">
                        <Award className="h-3 w-3 text-[#0f766e]" />
                        Chứng chỉ
                      </span>
                    )}
                  </div>

                  <p className="mt-3.5 text-[11px] font-semibold text-[#0f766e]">
                    {service.category.name}
                  </p>
                  <h3 className="mt-1 line-clamp-2 text-sm font-bold text-slate-900">
                    {service.name}
                  </h3>
                  <p className="mt-1.5 line-clamp-2 text-xs leading-relaxed text-slate-500">
                    {service.description ||
                      'Thực hiện tận nơi bởi chuyên gia cá nhân đã được kiểm duyệt.'}
                  </p>
                </div>

                <div className="mt-4 border-t border-slate-100 pt-3.5">
                  <div className="flex items-center justify-between gap-2">
                    <div>
                      <span className="block text-[10px] font-medium text-slate-400">
                        Giá từ
                      </span>
                      <span className="text-sm font-bold text-slate-900">
                        {formatVnd(service.minPriceAmount)}
                      </span>
                    </div>
                    {service.defaultDurationMinutes && (
                      <span className="inline-flex items-center gap-1 text-xs text-slate-500">
                        <Clock className="h-3.5 w-3.5 text-slate-400" />
                        {service.defaultDurationMinutes} phút
                      </span>
                    )}
                  </div>

                  <button
                    type="button"
                    onClick={() => setPreviewService(service)}
                    className="mt-3.5 w-full rounded-xl border border-slate-200 bg-slate-50/80 py-2 text-xs font-semibold text-slate-700 transition-colors hover:border-[#0f766e] hover:bg-teal-50 hover:text-[#0f766e]"
                  >
                    Xem tiêu chuẩn &amp; chi tiết
                  </button>
                </div>
              </article>
            ))}
          </div>
        )}

        <div className="mt-6 flex flex-col items-center justify-between gap-3 rounded-xl border border-slate-200/80 bg-white px-4 py-3 text-xs text-slate-500 sm:flex-row">
          <div className="flex items-center gap-2">
            <span
              className={`h-2 w-2 rounded-full ${
                isLiveData ? 'bg-emerald-500' : 'bg-[#0f766e]'
              }`}
            />
            <span>
              {isLiveData
                ? 'Đang đồng bộ trực tiếp với danh mục dịch vụ Lambe.'
                : 'Hiển thị danh mục tiêu chuẩn của Lambe — xem đầy đủ giá theo chuyên gia trên ứng dụng.'}
            </span>
          </div>
          <button
            type="button"
            onClick={() => onOpenDownload('customer')}
            className="font-semibold text-[#0f766e] hover:underline"
          >
            Tải ứng dụng để đặt lịch →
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
