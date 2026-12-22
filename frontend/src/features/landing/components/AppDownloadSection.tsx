import { CheckCircle2, ExternalLink, QrCode, Smartphone } from 'lucide-react';
import { openSafeExternalUrl } from '../../../lib/safe-url';
import { LANDING_CONFIG } from '../data/landing-config';

interface AppDownloadSectionProps {
  onOpenDownload: (source?: 'customer' | 'provider') => void;
}

export function AppDownloadSection({ onOpenDownload }: AppDownloadSectionProps) {
  return (
    <section className="border-t border-slate-200/80 bg-white py-16 sm:py-20">
      <div className="landing-container">
        <div className="grid items-center gap-8 rounded-2xl border border-slate-200/80 bg-slate-50 p-6 sm:p-10 lg:grid-cols-12">
          <div className="lg:col-span-8">
            <p className="text-xs font-bold uppercase tracking-wider text-[#0f766e]">
              Ứng dụng di động Lambe
            </p>
            <h2 className="mt-1.5 text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl">
              Một ứng dụng duy nhất cho Khách hàng và Chuyên gia
            </h2>
            <p className="mt-2.5 max-w-xl text-sm leading-relaxed text-slate-600">
              Cài đặt Lambe để tìm chuyên gia gần nhà, nhận tư vấn từ Trợ lý AI và quản lý
              lịch hẹn minh bạch — không thu phí đặt cọc trước.
            </p>

            <ul className="mt-5 grid gap-2 text-xs font-medium text-slate-600 sm:grid-cols-2">
              <li className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4 shrink-0 text-[#0f766e]" />
                <span>Đăng nhập SĐT OTP / Google / Facebook</span>
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4 shrink-0 text-[#0f766e]" />
                <span>Trợ lý AI gợi ý dịch vụ theo giá thực</span>
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4 shrink-0 text-[#0f766e]" />
                <span>Chat trực tiếp &amp; theo dõi GPS Live</span>
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4 shrink-0 text-[#0f766e]" />
                <span>Đăng ký đối tác cá nhân ngay trên app</span>
              </li>
            </ul>

            <div className="mt-6 flex flex-wrap gap-3">
              {LANDING_CONFIG.androidDownloadUrl ? (
                <button
                  type="button"
                  onClick={() => openSafeExternalUrl(LANDING_CONFIG.androidDownloadUrl)}
                  className="inline-flex items-center gap-2 rounded-xl bg-[#0f766e] px-5 py-2.5 text-sm font-semibold text-white shadow-sm transition-colors hover:bg-[#0d635c]"
                >
                  <Smartphone className="h-4 w-4" />
                  <span>Tải cho Android</span>
                  <ExternalLink className="h-3.5 w-3.5 text-teal-100" />
                </button>
              ) : (
                <button
                  type="button"
                  onClick={() => onOpenDownload('customer')}
                  className="inline-flex items-center gap-2 rounded-xl bg-[#0f766e] px-5 py-2.5 text-sm font-semibold text-white shadow-sm transition-colors hover:bg-[#0d635c]"
                >
                  <Smartphone className="h-4 w-4" />
                  <span>Tải ứng dụng Lambe</span>
                </button>
              )}

              {LANDING_CONFIG.iosDownloadUrl ? (
                <button
                  type="button"
                  onClick={() => openSafeExternalUrl(LANDING_CONFIG.iosDownloadUrl)}
                  className="inline-flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 transition-colors hover:bg-slate-100"
                >
                  <Smartphone className="h-4 w-4 text-[#0f766e]" />
                  <span>Tải trên App Store</span>
                  <ExternalLink className="h-3.5 w-3.5 text-slate-400" />
                </button>
              ) : (
                <button
                  type="button"
                  onClick={() => onOpenDownload('provider')}
                  className="inline-flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 transition-colors hover:bg-slate-100"
                >
                  <span>Hướng dẫn đăng ký Chuyên gia</span>
                </button>
              )}
            </div>
          </div>

          <div className="lg:col-span-4">
            <div className="rounded-xl border border-slate-200/80 bg-white p-5 text-center shadow-xs">
              <div className="mx-auto flex h-28 w-28 items-center justify-center rounded-xl border border-slate-200 bg-slate-50 text-[#0f766e]">
                <QrCode className="h-20 w-20 stroke-[1.4]" />
              </div>
              <p className="mt-3.5 text-sm font-semibold text-slate-900">
                Quét mã mở ứng dụng
              </p>
              <p className="mt-1 text-xs text-slate-500">
                Hỗ trợ trải nghiệm Flutter Mobile cho Khách hàng &amp; Chuyên gia.
              </p>
              <button
                type="button"
                onClick={() => onOpenDownload('customer')}
                className="mt-3.5 w-full rounded-xl border border-slate-200 bg-slate-50 py-2 text-xs font-semibold text-slate-700 transition-colors hover:border-[#0f766e] hover:bg-teal-50 hover:text-[#0f766e]"
              >
                Xem hướng dẫn cài đặt
              </button>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
