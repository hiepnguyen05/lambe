import { useEffect } from 'react';
import {
  CheckCircle2,
  ExternalLink,
  QrCode,
  ShieldCheck,
  Smartphone,
  Sparkles,
  X,
} from 'lucide-react';
import { openSafeExternalUrl } from '../../../lib/safe-url';
import { LANDING_CONFIG } from '../data/landing-config';

interface AppDownloadModalProps {
  isOpen: boolean;
  source: 'customer' | 'provider';
  onClose: () => void;
}

export function AppDownloadModal({ isOpen, source, onClose }: AppDownloadModalProps) {
  useEffect(() => {
    if (!isOpen) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [isOpen, onClose]);

  if (!isOpen) return null;

  const isProvider = source === 'provider';

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-on-surface/55 p-4 backdrop-blur-sm"
      role="dialog"
      aria-modal="true"
      aria-labelledby="lambe-download-modal-title"
      onClick={onClose}
    >
      <div
        className="relative w-full max-w-lg overflow-hidden rounded-3xl border border-surface-variant/70 bg-white shadow-2xl"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="bg-gradient-to-br from-primary to-primary-container px-6 py-6 text-white">
          <button
            type="button"
            onClick={onClose}
            aria-label="Đóng hộp thoại tải ứng dụng"
            className="absolute right-4 top-4 inline-flex h-9 w-9 items-center justify-center rounded-full bg-white/15 text-white transition-colors hover:bg-white/25"
          >
            <X className="h-5 w-5" />
          </button>

          <div className="inline-flex items-center gap-1.5 rounded-full bg-white/15 px-3 py-1 text-xs font-semibold text-primary-fixed">
            <Sparkles className="h-3.5 w-3.5" />
            <span>{isProvider ? 'Dành cho Chuyên gia cá nhân' : 'Ứng dụng Lambe Mobile'}</span>
          </div>

          <h2 id="lambe-download-modal-title" className="mt-3 text-xl font-bold sm:text-2xl">
            {isProvider
              ? 'Đăng ký trở thành Chuyên gia trên ứng dụng Lambe'
              : 'Tải ứng dụng Lambe để đặt lịch tận nơi'}
          </h2>
          <p className="mt-1.5 text-sm text-brand-100">
            {isProvider
              ? 'Một ứng dụng duy nhất — xác minh SĐT OTP, nộp hồ sơ KYC, chứng chỉ & portfolio và bắt đầu nhận đơn gần bạn.'
              : 'Trải nghiệm tìm chuyên gia gần nhà, chat trực tiếp, tư vấn AI và theo dõi lộ trình thời gian thực.'}
          </p>
        </div>

        <div className="space-y-5 p-6">
          <div className="flex flex-col items-center gap-4 rounded-2xl border border-brand-100 bg-brand-50/60 p-4 sm:flex-row">
            <div className="flex h-24 w-24 shrink-0 flex-col items-center justify-center rounded-2xl border border-brand-200 bg-white text-primary shadow-sm">
              <QrCode className="h-14 w-14 stroke-[1.6]" />
              <span className="mt-1 text-[10px] font-bold uppercase tracking-wide text-primary-container">
                Lambe App
              </span>
            </div>
            <div className="text-center sm:text-left">
              <p className="text-sm font-bold text-on-surface">
                1 ứng dụng cho cả Khách hàng & Chuyên gia
              </p>
              <p className="mt-1 text-xs leading-relaxed text-slate-600">
                Hỗ trợ đăng nhập nhanh bằng Số điện thoại (OTP), Google hoặc Facebook qua
                Firebase Authentication.
              </p>
            </div>
          </div>

          <div className="grid gap-3 sm:grid-cols-2">
            {LANDING_CONFIG.androidDownloadUrl ? (
              <button
                type="button"
                onClick={() => openSafeExternalUrl(LANDING_CONFIG.androidDownloadUrl)}
                className="flex items-center justify-between rounded-2xl bg-on-surface px-4 py-3.5 text-left text-white transition-all hover:bg-slate-800"
              >
                <div className="flex items-center gap-3">
                  <Smartphone className="h-5 w-5 text-primary-fixed" />
                  <div>
                    <span className="block text-[10px] uppercase tracking-wider text-slate-300">
                      Android
                    </span>
                    <span className="text-sm font-bold">Tải bản Android</span>
                  </div>
                </div>
                <ExternalLink className="h-4 w-4 text-slate-300" />
              </button>
            ) : (
              <div className="flex items-center justify-between rounded-2xl border border-brand-200 bg-brand-50/70 px-4 py-3.5 text-left">
                <div className="flex items-center gap-3">
                  <Smartphone className="h-5 w-5 text-primary" />
                  <div>
                    <span className="block text-[10px] font-semibold uppercase tracking-wider text-primary-container">
                      Android APK / Play
                    </span>
                    <span className="text-sm font-bold text-on-surface">Bản trải nghiệm Flutter</span>
                  </div>
                </div>
                <span className="rounded-full bg-white px-2 py-0.5 text-[10px] font-bold text-primary">
                  Sẵn sàng
                </span>
              </div>
            )}

            {LANDING_CONFIG.iosDownloadUrl ? (
              <button
                type="button"
                onClick={() => openSafeExternalUrl(LANDING_CONFIG.iosDownloadUrl)}
                className="flex items-center justify-between rounded-2xl border border-slate-200 bg-white px-4 py-3.5 text-left text-on-surface transition-all hover:border-primary/40 hover:bg-surface"
              >
                <div className="flex items-center gap-3">
                  <Smartphone className="h-5 w-5 text-primary" />
                  <div>
                    <span className="block text-[10px] uppercase tracking-wider text-slate-500">
                      iOS
                    </span>
                    <span className="text-sm font-bold">Tải trên App Store</span>
                  </div>
                </div>
                <ExternalLink className="h-4 w-4 text-slate-400" />
              </button>
            ) : (
              <div className="flex items-center justify-between rounded-2xl border border-slate-200 bg-slate-50 px-4 py-3.5 text-left">
                <div className="flex items-center gap-3">
                  <Smartphone className="h-5 w-5 text-slate-400" />
                  <div>
                    <span className="block text-[10px] font-semibold uppercase tracking-wider text-slate-400">
                      iOS App Store
                    </span>
                    <span className="text-sm font-bold text-slate-600">Đang phát hành</span>
                  </div>
                </div>
                <span className="rounded-full bg-slate-200/80 px-2 py-0.5 text-[10px] font-semibold text-slate-600">
                  Sắp có
                </span>
              </div>
            )}
          </div>

          <ul className="space-y-2 border-t border-slate-100 pt-4 text-xs text-slate-600">
            <li className="flex items-center gap-2">
              <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-600" />
              <span>
                {isProvider
                  ? 'Nạp ví đối tác tức thì bằng mã QR SePay, minh bạch hoa hồng từng đơn.'
                  : 'Thanh toán tiền mặt trực tiếp sau khi hoàn tất dịch vụ, không cọc trước.'}
              </span>
            </li>
            <li className="flex items-center gap-2">
              <ShieldCheck className="h-4 w-4 shrink-0 text-primary-container" />
              <span>
                Hỗ trợ kỹ thuật & cài đặt qua {LANDING_CONFIG.supportEmail} hoặc hotline{' '}
                {LANDING_CONFIG.supportHotline}.
              </span>
            </li>
          </ul>
        </div>
      </div>
    </div>
  );
}
