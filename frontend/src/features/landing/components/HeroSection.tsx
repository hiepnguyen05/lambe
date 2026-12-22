import { ArrowRight, Smartphone } from 'lucide-react';
import { HeroPhoneMockup } from './HeroPhoneMockup';

interface HeroSectionProps {
  onOpenDownload: (source?: 'customer' | 'provider') => void;
}

const HERO_METRICS = [
  {
    value: '100% KYC',
    label: 'Chuyên gia cá nhân được thẩm định hồ sơ & chứng chỉ',
  },
  {
    value: '0đ đặt cọc',
    label: 'Thanh toán tiền mặt trực tiếp sau khi hoàn tất dịch vụ',
  },
  {
    value: 'GPS & SOS',
    label: 'Che địa chỉ trước khi khớp đơn và bảo vệ xuyên suốt',
  },
] as const;

export function HeroSection({ onOpenDownload }: HeroSectionProps) {
  return (
    <section className="relative overflow-hidden border-b border-slate-200/80 bg-white py-14 sm:py-20">
      {/* Subtle radial sheen matching AdminLoginScreen */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-0 bg-[radial-gradient(circle_at_75%_25%,rgba(15,118,110,0.06),transparent_55%)]"
      />

      <div className="landing-container relative">
        <div className="grid items-center gap-10 lg:grid-cols-12 lg:gap-12">
          {/* Left: Clear editorial copy */}
          <div className="lg:col-span-6">
            <p className="text-xs font-bold uppercase tracking-wider text-[#0f766e]">
              Nền tảng đặt lịch làm đẹp tận nơi
            </p>

            <h1 className="mt-3 text-3xl font-extrabold leading-[1.15] tracking-tight text-slate-900 sm:text-4xl lg:text-[44px]">
              Đặt lịch làm đẹp tại nhà cùng chuyên gia đã kiểm duyệt
            </h1>

            <p className="mt-4 text-base leading-relaxed text-slate-600">
              Lambe kết nối bạn với các chuyên gia làm đẹp cá nhân gần địa chỉ thực hiện.
              Bảng giá niêm yết đã thẩm định, trợ lý AI tư vấn đúng nhu cầu và thanh toán
              tiền mặt sau khi bạn hài lòng.
            </p>

            <div className="mt-7 flex flex-wrap items-center gap-3">
              <button
                type="button"
                onClick={() => onOpenDownload('customer')}
                className="inline-flex items-center gap-2 rounded-xl bg-[#0f766e] px-5 py-3 text-sm font-semibold text-white shadow-sm transition-colors hover:bg-[#0d635c] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#0f766e]/40 focus-visible:ring-offset-2"
              >
                <Smartphone className="h-4 w-4" />
                <span>Tải ứng dụng Lambe</span>
              </button>

              <a
                href="#dich-vu"
                className="inline-flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-5 py-3 text-sm font-semibold text-slate-700 transition-colors hover:bg-slate-50 hover:text-slate-900"
              >
                <span>Xem danh mục dịch vụ</span>
                <ArrowRight className="h-4 w-4 text-slate-400" />
              </a>
            </div>

            <div className="mt-9 grid gap-5 border-t border-slate-200/80 pt-7 sm:grid-cols-3">
              {HERO_METRICS.map((item) => (
                <div key={item.value}>
                  <p className="text-base font-bold tracking-tight text-slate-900">
                    {item.value}
                  </p>
                  <p className="mt-1 text-xs leading-relaxed text-slate-500">
                    {item.label}
                  </p>
                </div>
              ))}
            </div>
          </div>

          {/* Right: Structured App Preview Card */}
          <div className="lg:col-span-6">
            <HeroPhoneMockup />
          </div>
        </div>
      </div>
    </section>
  );
}
