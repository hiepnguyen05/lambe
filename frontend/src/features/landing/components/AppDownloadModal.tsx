import { useEffect } from 'react';
import {
  CheckCircle2,
  ExternalLink,
  QrCode,
  ShieldCheck,
  Smartphone,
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
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/45 p-4 backdrop-blur-xs"
      role="dialog"
      aria-modal="true"
      aria-labelledby="lambe-download-modal-title"
      onClick={onClose}
    >
      <div
        className="relative w-full max-w-lg overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-xl"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4 border-b border-slate-100 px-6 py-5">
          <div>
            <p className="text-xs font-semibold uppercase tracking-wider text-[#0f766e]">
              {isProvider ? 'Đối tác chuyên gia cá nhân' : 'Ứng dụng Lambe Mobile'}
            </p>
            <h2
              id="lambe-download-modal-title"
              className="mt-1 text-lg font-bold tracking-tight text-slate-900"
            >
              {isProvider
                ? 'Đăng ký Chuyên gia trên ứng dụng Lambe'
                : 'Tải ứng dụng Lambe để đặt lịch tận nơi'}
            </h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Đóng hộp thoại tải ứng dụng"
            className="inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-lg text-slate-400 transition-colors hover:bg-slate-100 hover:text-slate-700"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        <div className="space-y-5 p-6">
          <div className="flex flex-col items-center gap-4 rounded-xl border border-slate-200/80 bg-slate-50 p-4 sm:flex-row">
            <div className="flex h-20 w-20 shrink-0 items-center justify-center rounded-xl border border-slate-200 bg-white text-[#0f766e]">
              <QrCode className="h-12 w-12 stroke-[1.5]" />
            </div>
            <div className="text-center sm:text-left">
              <p className="text-sm font-semibold text-slate-900">
                1 ứng dụng duy nhất cho Khách hàng &amp; Chuyên gia
              </p>
              <p className="mt-1 text-xs leading-relaxed text-slate-500">
                {isProvider
                  ? 'Đăng nhập xác minh SĐT OTP, nộp hồ sơ KYC, chứng chỉ & portfolio để kích hoạt nhận đơn.'
                  : 'Tìm chuyên gia gần nhà, trò chuyện trực tiếp, theo dõi GPS và thanh toán tiền mặt sau khi hoàn tất.'}
              </p>
            </div>
          </div>

          <div className="grid gap-3 sm:grid-cols-2">
            {LANDING_CONFIG.androidDownloadUrl ? (
              <button
                type="button"
                onClick={() => openSafeExternalUrl(LANDING_CONFIG.androidDownloadUrl)}
                className="flex items-center justify-between rounded-xl bg-[#0f766e] px-4 py-3 text-left text-white transition-colors hover:bg-[#0d635c]"
              >
                <div className="flex items-center gap-2.5">
                  <Smartphone className="h-4 w-4" />
                  <div>
                    <span className="block text-[10px] uppercase tracking-wider text-teal-100">
                      Android
                    </span>
                    <span className="text-sm font-semibold">Tải bản Android</span>
                  </div>
                </div>
                <ExternalLink className="h-4 w-4 text-teal-100" />
              </button>
            ) : (
              <div className="flex items-center justify-between rounded-xl border border-teal-200/80 bg-teal-50/60 px-4 py-3 text-left">
                <div className="flex items-center gap-2.5">
                  <Smartphone className="h-4 w-4 text-[#0f766e]" />
                  <div>
                    <span className="block text-[10px] font-semibold uppercase tracking-wider text-[#0f766e]">
                      Android APK
                    </span>
                    <span className="text-sm font-semibold text-slate-900">Bản Flutter Mobile</span>
                  </div>
                </div>
                <span className="rounded-md bg-white px-2 py-0.5 text-[10px] font-semibold text-[#0f766e] border border-teal-200/70">
                  Sẵn sàng
                </span>
              </div>
            )}

            {LANDING_CONFIG.iosDownloadUrl ? (
              <button
                type="button"
                onClick={() => openSafeExternalUrl(LANDING_CONFIG.iosDownloadUrl)}
                className="flex items-center justify-between rounded-xl border border-slate-200 bg-white px-4 py-3 text-left text-slate-900 transition-colors hover:bg-slate-50"
              >
                <div className="flex items-center gap-2.5">
                  <Smartphone className="h-4 w-4 text-[#0f766e]" />
                  <div>
                    <span className="block text-[10px] uppercase tracking-wider text-slate-400">
                      iOS
                    </span>
                    <span className="text-sm font-semibold">Tải trên App Store</span>
                  </div>
                </div>
                <ExternalLink className="h-4 w-4 text-slate-400" />
              </button>
            ) : (
              <div className="flex items-center justify-between rounded-xl border border-slate-200 bg-slate-50 px-4 py-3 text-left">
                <div className="flex items-center gap-2.5">
                  <Smartphone className="h-4 w-4 text-slate-400" />
                  <div>
                    <span className="block text-[10px] font-semibold uppercase tracking-wider text-slate-400">
                      iOS App Store
                    </span>
                    <span className="text-sm font-semibold text-slate-600">Đang phát hành</span>
                  </div>
                </div>
                <span className="rounded-md bg-slate-200/70 px-2 py-0.5 text-[10px] font-semibold text-slate-600">
                  Sắp có
                </span>
              </div>
            )}
          </div>

          <ul className="space-y-2 border-t border-slate-100 pt-4 text-xs text-slate-500">
            <li className="flex items-center gap-2">
              <CheckCircle2 className="h-4 w-4 shrink-0 text-[#0f766e]" />
              <span>
                {isProvider
                  ? 'Nạp ví đối tác tức thì qua SePay QR, đối soát hoa hồng rõ ràng theo từng đơn.'
                  : 'Thanh toán tiền mặt trực tiếp sau khi dịch vụ hoàn tất, không thu cọc trước.'}
              </span>
            </li>
            <li className="flex items-center gap-2">
              <ShieldCheck className="h-4 w-4 shrink-0 text-slate-400" />
              <span>
                Hỗ trợ cài đặt: {LANDING_CONFIG.supportEmail} · {LANDING_CONFIG.supportHotline}
              </span>
            </li>
          </ul>
        </div>
      </div>
    </div>
  );
}
