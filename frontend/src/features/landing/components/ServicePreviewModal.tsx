import { useEffect } from 'react';
import {
  Award,
  Banknote,
  Clock,
  Image as ImageIcon,
  ShieldCheck,
  Smartphone,
  Users,
  X,
} from 'lucide-react';
import { LambeIcon } from '../../../components/ui/LambeIcon';
import { formatVnd } from '../../../lib/formatters';
import type { PublicService } from '../types/public-catalog.types';

interface ServicePreviewModalProps {
  service: PublicService | null;
  onClose: () => void;
  onBookInApp: () => void;
}

function getAudienceLabel(audience: string): string {
  switch ((audience || 'ALL').toUpperCase()) {
    case 'FEMALE':
      return 'Dành cho Nữ';
    case 'MALE':
      return 'Dành cho Nam';
    default:
      return 'Phù hợp Nam & Nữ';
  }
}

export function ServicePreviewModal({
  service,
  onClose,
  onBookInApp,
}: ServicePreviewModalProps) {
  useEffect(() => {
    if (!service) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [service, onClose]);

  if (!service) return null;

  const hasRange = service.maxPriceAmount > service.minPriceAmount;

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-on-surface/55 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
      aria-labelledby="service-preview-title"
      onClick={onClose}
    >
      <div
        className="relative w-full max-w-lg overflow-hidden rounded-3xl border border-surface-variant/70 bg-white shadow-2xl"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4 border-b border-slate-100 bg-brand-50/60 p-6">
          <div className="flex items-start gap-3.5">
            <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl border border-brand-100 bg-white text-primary shadow-sm">
              <LambeIcon nameOrUrl={service.iconUrl} className="h-6 w-6" />
            </div>
            <div>
              <span className="inline-block rounded-full bg-white px-2.5 py-0.5 text-[11px] font-semibold text-primary-container">
                {service.category.name}
              </span>
              <h3 id="service-preview-title" className="mt-1.5 text-lg font-bold text-on-surface">
                {service.name}
              </h3>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Đóng chi tiết dịch vụ"
            className="inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-white text-slate-500 transition-colors hover:text-on-surface"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        <div className="space-y-5 p-6">
          <p className="text-sm leading-relaxed text-slate-600">
            {service.description ||
              'Dịch vụ làm đẹp tận nơi do chuyên gia cá nhân đã kiểm duyệt trên Lambe trực tiếp thực hiện tại địa chỉ của bạn.'}
          </p>

          <div className="grid grid-cols-2 gap-3">
            <div className="rounded-2xl border border-surface-variant/60 bg-surface p-3.5">
              <span className="flex items-center gap-1.5 text-xs font-medium text-slate-500">
                <Banknote className="h-3.5 w-3.5 text-primary-container" />
                Khung giá niêm yết
              </span>
              <p className="mt-1 text-sm font-bold text-on-surface">
                {hasRange
                  ? `${formatVnd(service.minPriceAmount)} – ${formatVnd(service.maxPriceAmount)}`
                  : `Từ ${formatVnd(service.minPriceAmount)}`}
              </p>
            </div>
            <div className="rounded-2xl border border-surface-variant/60 bg-surface p-3.5">
              <span className="flex items-center gap-1.5 text-xs font-medium text-slate-500">
                <Clock className="h-3.5 w-3.5 text-primary-container" />
                Thời lượng dự kiến
              </span>
              <p className="mt-1 text-sm font-bold text-on-surface">
                {service.defaultDurationMinutes
                  ? `Khoảng ${service.defaultDurationMinutes} phút`
                  : 'Linh hoạt theo gói'}
              </p>
            </div>
          </div>

          <div className="rounded-2xl border border-brand-100 bg-brand-50/50 p-4">
            <p className="text-xs font-bold uppercase tracking-wider text-primary">
              Tiêu chuẩn thẩm định chuyên gia cho dịch vụ này
            </p>
            <ul className="mt-2.5 space-y-2 text-xs text-slate-700">
              <li className="flex items-center gap-2">
                <Users className="h-4 w-4 shrink-0 text-primary-container" />
                <span>{getAudienceLabel(service.targetAudience)}</span>
              </li>
              {service.requiresCertificate && (
                <li className="flex items-center gap-2">
                  <Award className="h-4 w-4 shrink-0 text-secondary" />
                  <span>Bắt buộc kiểm duyệt chứng chỉ hành nghề chuyên môn</span>
                </li>
              )}
              {service.minExperienceYears > 0 && (
                <li className="flex items-center gap-2">
                  <ShieldCheck className="h-4 w-4 shrink-0 text-primary-container" />
                  <span>Kinh nghiệm tối thiểu {service.minExperienceYears} năm thực tế</span>
                </li>
              )}
              {service.minPortfolioImages > 0 && (
                <li className="flex items-center gap-2">
                  <ImageIcon className="h-4 w-4 shrink-0 text-primary-container" />
                  <span>Tối thiểu {service.minPortfolioImages} ảnh tác phẩm thực tế đã duyệt</span>
                </li>
              )}
            </ul>
          </div>

          <div className="flex flex-col gap-2.5 sm:flex-row sm:items-center sm:justify-between">
            <p className="text-xs text-slate-500">
              Thanh toán tiền mặt sau khi hoàn tất dịch vụ.
            </p>
            <button
              type="button"
              onClick={() => {
                onClose();
                onBookInApp();
              }}
              className="inline-flex items-center justify-center gap-2 rounded-full bg-primary px-5 py-2.5 text-sm font-bold text-white shadow-elevated transition-colors hover:bg-primary-container"
            >
              <Smartphone className="h-4 w-4" />
              <span>Đặt lịch trên App</span>
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
