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
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/45 p-4 backdrop-blur-xs"
      role="dialog"
      aria-modal="true"
      aria-labelledby="service-preview-title"
      onClick={onClose}
    >
      <div
        className="relative w-full max-w-lg overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-xl"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4 border-b border-slate-100 px-6 py-5">
          <div className="flex items-start gap-3.5">
            <div className="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-teal-100 bg-teal-50 text-[#0f766e]">
              <LambeIcon nameOrUrl={service.iconUrl} className="h-5 w-5" />
            </div>
            <div>
              <p className="text-xs font-semibold text-[#0f766e]">{service.category.name}</p>
              <h3 id="service-preview-title" className="mt-0.5 text-lg font-bold text-slate-900">
                {service.name}
              </h3>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Đóng chi tiết dịch vụ"
            className="inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-lg text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="space-y-5 p-6">
          <p className="text-sm leading-relaxed text-slate-600">
            {service.description ||
              'Dịch vụ làm đẹp tận nơi do chuyên gia cá nhân đã kiểm duyệt trên Lambe trực tiếp thực hiện tại địa chỉ của bạn.'}
          </p>

          <div className="grid grid-cols-2 gap-3">
            <div className="rounded-xl border border-slate-200/80 bg-slate-50 p-3.5">
              <span className="flex items-center gap-1.5 text-xs font-medium text-slate-500">
                <Banknote className="h-3.5 w-3.5 text-[#0f766e]" />
                Khung giá niêm yết
              </span>
              <p className="mt-1 text-sm font-bold text-slate-900">
                {hasRange
                  ? `${formatVnd(service.minPriceAmount)} – ${formatVnd(service.maxPriceAmount)}`
                  : `Từ ${formatVnd(service.minPriceAmount)}`}
              </p>
            </div>
            <div className="rounded-xl border border-slate-200/80 bg-slate-50 p-3.5">
              <span className="flex items-center gap-1.5 text-xs font-medium text-slate-500">
                <Clock className="h-3.5 w-3.5 text-[#0f766e]" />
                Thời lượng dự kiến
              </span>
              <p className="mt-1 text-sm font-bold text-slate-900">
                {service.defaultDurationMinutes
                  ? `Khoảng ${service.defaultDurationMinutes} phút`
                  : 'Linh hoạt theo gói'}
              </p>
            </div>
          </div>

          <div className="rounded-xl border border-slate-200/80 bg-slate-50/70 p-4">
            <p className="text-xs font-bold uppercase tracking-wider text-slate-700">
              Tiêu chuẩn thẩm định chuyên gia
            </p>
            <ul className="mt-2.5 space-y-2 text-xs text-slate-600">
              <li className="flex items-center gap-2">
                <Users className="h-4 w-4 shrink-0 text-[#0f766e]" />
                <span>{getAudienceLabel(service.targetAudience)}</span>
              </li>
              {service.requiresCertificate && (
                <li className="flex items-center gap-2">
                  <Award className="h-4 w-4 shrink-0 text-[#0f766e]" />
                  <span>Bắt buộc kiểm duyệt chứng chỉ hành nghề chuyên môn</span>
                </li>
              )}
              {service.minExperienceYears > 0 && (
                <li className="flex items-center gap-2">
                  <ShieldCheck className="h-4 w-4 shrink-0 text-[#0f766e]" />
                  <span>Kinh nghiệm tối thiểu {service.minExperienceYears} năm thực tế</span>
                </li>
              )}
              {service.minPortfolioImages > 0 && (
                <li className="flex items-center gap-2">
                  <ImageIcon className="h-4 w-4 shrink-0 text-[#0f766e]" />
                  <span>Tối thiểu {service.minPortfolioImages} ảnh tác phẩm thực tế đã duyệt</span>
                </li>
              )}
            </ul>
          </div>

          <div className="flex flex-col gap-3 border-t border-slate-100 pt-4 sm:flex-row sm:items-center sm:justify-between">
            <p className="text-xs text-slate-500">
              Thanh toán tiền mặt sau khi hoàn tất dịch vụ.
            </p>
            <button
              type="button"
              onClick={() => {
                onClose();
                onBookInApp();
              }}
              className="inline-flex items-center justify-center gap-2 rounded-xl bg-[#0f766e] px-4 py-2.5 text-sm font-medium text-white shadow-sm transition-colors hover:bg-[#0d635c]"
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
