import { CheckCircle2, ExternalLink, QrCode, Smartphone } from 'lucide-react';
import { openSafeExternalUrl } from '../../../lib/safe-url';
import { LANDING_CONFIG } from '../data/landing-config';

interface AppDownloadSectionProps {
  onOpenDownload: (source?: 'customer' | 'provider') => void;
}

export function AppDownloadSection({ onOpenDownload }: AppDownloadSectionProps) {
  return (
    <section className="border-y border-surface-variant/60 bg-white py-16 sm:py-24">
      <div className="landing-container">
        <div className="grid items-center gap-10 rounded-3xl border border-brand-100 bg-gradient-to-br from-brand-50/90 via-surface to-secondary-fixed/25 p-6 sm:p-10 lg:grid-cols-12 lg:p-12">
          <div className="lg:col-span-7">
            <span className="inline-flex items-center gap-1.5 rounded-full bg-white px-3.5 py-1 text-xs font-bold text-primary shadow-sm">
              <Smartphone className="h-3.5 w-3.5" />
              <span>1 ứng dụng cho cả Khách hàng &amp; Chuyên gia</span>
            </span>

            <h2 className="mt-4 text-3xl font-extrabold tracking-tight text-on-surface sm:text-4xl">
              Sẵn sàng trải nghiệm làm đẹp tận nơi chuẩn mực?
            </h2>

            <p className="mt-3 max-w-xl text-sm leading-relaxed text-slate-600 sm:text-base">
              Tải ứng dụng Lambe để khám phá chuyên gia gần nhà, nhận gợi ý từ Trợ lý AI
              và đặt lịch chỉ trong vài chạm — hoàn toàn miễn phí, không thu phí đặt cọc.
            </p>

            <ul className="mt-6 grid gap-2.5 text-sm text-slate-700 sm:grid-cols-2">
              <li className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4 shrink-0 text-primary-container" />
                <span>Đăng nhập SĐT OTP / Google / Facebook</span>
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4 shrink-0 text-primary-container" />
                <span>Trợ lý AI tư vấn &amp; gợi ý dịch vụ</span>
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4 shrink-0 text-primary-container" />
                <span>Chat trực tiếp &amp; theo dõi GPS Live</span>
              </li>
              <li className="flex items-center gap-2">
                <CheckCircle2 className="h-4 w-4 shrink-0 text-primary-container" />
                <span>Hỗ trợ đăng ký Chuyên gia ngay trên app</span>
              </li>
            </ul>

            <div className="mt-8 flex flex-wrap gap-3">
              {LANDING_CONFIG.androidDownloadUrl ? (
                <button
                  type="button"
                  onClick={() => openSafeExternalUrl(LANDING_CONFIG.androidDownloadUrl)}
                  className="inline-flex items-center gap-2.5 rounded-2xl bg-on-surface px-5 py-3.5 text-sm font-bold text-white shadow-elevated transition-colors hover:bg-slate-800"
                >
                  <Smartphone className="h-4 w-4 text-primary-fixed" />
                  <span>Tải cho Android</span>
                  <ExternalLink className="h-3.5 w-3.5 text-slate-300" />
                </button>
              ) : (
                <button
                  type="button"
                  onClick={() => onOpenDownload('customer')}
                  className="inline-flex items-center gap-2.5 rounded-2xl bg-primary px-6 py-3.5 text-sm font-bold text-white shadow-elevated transition-colors hover:bg-primary-container"
                >
                  <Smartphone className="h-4 w-4" />
                  <span>Tải ứng dụng Lambe</span>
                </button>
              )}

              {LANDING_CONFIG.iosDownloadUrl ? (
                <button
                  type="button"
                  onClick={() => openSafeExternalUrl(LANDING_CONFIG.iosDownloadUrl)}
                  className="inline-flex items-center gap-2.5 rounded-2xl border border-slate-300 bg-white px-5 py-3.5 text-sm font-bold text-on-surface transition-colors hover:border-primary/40 hover:text-primary"
                >
                  <Smartphone className="h-4 w-4 text-primary" />
                  <span>Tải trên App Store</span>
                  <ExternalLink className="h-3.5 w-3.5 text-slate-400" />
                </button>
              ) : (
                <button
                  type="button"
                  onClick={() => onOpenDownload('provider')}
                  className="inline-flex items-center gap-2.5 rounded-2xl border border-primary/25 bg-white px-5 py-3.5 text-sm font-bold text-primary transition-colors hover:bg-brand-50"
                >
                  <span>Hướng dẫn đăng ký Chuyên gia</span>
                </button>
              )}
            </div>
          </div>

          <div className="lg:col-span-5">
            <div className="mx-auto max-w-sm rounded-3xl border border-surface-variant/70 bg-white p-6 text-center shadow-elevated">
              <div className="mx-auto flex h-36 w-36 flex-col items-center justify-center rounded-3xl border border-brand-100 bg-brand-50/70 text-primary">
                <QrCode className="h-24 w-24 stroke-[1.4]" />
              </div>
              <p className="mt-4 text-sm font-bold text-on-surface">
                Quét mã để mở liên kết ứng dụng
              </p>
              <p className="mt-1 text-xs leading-relaxed text-slate-500">
                Hỗ trợ trải nghiệm mượt mà trên Flutter Mobile cho Khách hàng và Chuyên
                gia cá nhân.
              </p>
              <button
                type="button"
                onClick={() => onOpenDownload('customer')}
                className="mt-4 w-full rounded-xl bg-brand-50 py-2.5 text-xs font-bold text-primary transition-colors hover:bg-brand-100"
              >
                Xem chi tiết cài đặt &amp; hỗ trợ
              </button>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
