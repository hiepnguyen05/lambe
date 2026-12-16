import { ArrowDownRight, CheckCircle2, ShieldCheck, Smartphone } from 'lucide-react';
import { TRUST_STRIP_ITEMS } from '../data/landing-content';
import { HeroPhoneMockup } from './HeroPhoneMockup';

interface HeroSectionProps {
  onOpenDownload: (source?: 'customer' | 'provider') => void;
}

export function HeroSection({ onOpenDownload }: HeroSectionProps) {
  return (
    <section className="relative overflow-hidden bg-gradient-to-b from-brand-50/70 via-surface to-surface pb-14 pt-10 sm:pb-20 sm:pt-14 lg:pb-24 lg:pt-16">
      {/* Subtle decorative radial layers */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute -left-24 top-0 h-80 w-80 rounded-full bg-primary-fixed/25 blur-3xl"
      />
      <div
        aria-hidden="true"
        className="pointer-events-none absolute -right-24 top-16 h-80 w-80 rounded-full bg-secondary-fixed/35 blur-3xl"
      />

      <div className="landing-container relative">
        <div className="grid items-center gap-12 lg:grid-cols-12 lg:gap-10">
          {/* Left column: Value Proposition */}
          <div className="lg:col-span-7">
            <div className="inline-flex items-center gap-2 rounded-full border border-brand-200/80 bg-white/90 px-3.5 py-1.5 text-xs font-semibold text-primary shadow-sm">
              <ShieldCheck className="h-4 w-4 text-primary-container" />
              <span>Nền tảng đặt lịch làm đẹp tận nơi có kiểm duyệt</span>
            </div>

            <h1 className="mt-6 text-4xl font-extrabold leading-[1.12] tracking-tight text-on-surface sm:text-5xl lg:text-[54px]">
              Làm đẹp chuẩn chuyên gia{' '}
              <span className="bg-gradient-to-r from-primary to-primary-container bg-clip-text text-transparent">
                ngay tại không gian của bạn
              </span>
            </h1>

            <p className="mt-5 max-w-xl text-base leading-relaxed text-slate-600 sm:text-lg">
              Lambe kết nối bạn với <strong>chuyên gia làm đẹp cá nhân đã thẩm định KYC &amp; chứng chỉ</strong>{' '}
              ngay gần nhà. Giá dịch vụ niêm yết minh bạch, trợ lý AI tư vấn chuẩn nhu cầu
              và chỉ thanh toán tiền mặt sau khi hoàn thành.
            </p>

            <div className="mt-8 flex flex-wrap items-center gap-3.5">
              <button
                type="button"
                onClick={() => onOpenDownload('customer')}
                className="inline-flex items-center gap-2.5 rounded-full bg-primary px-6 py-3.5 text-sm font-bold text-white shadow-elevated transition-all hover:bg-primary-container focus:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2 sm:px-7 sm:text-base"
              >
                <Smartphone className="h-4 w-4 sm:h-5 sm:w-5" />
                <span>Tải ứng dụng Lambe</span>
              </button>

              <a
                href="#dich-vu"
                className="inline-flex items-center gap-2 rounded-full border border-slate-300/80 bg-white px-6 py-3.5 text-sm font-bold text-on-surface transition-all hover:border-primary/40 hover:bg-brand-50/50 hover:text-primary sm:px-7 sm:text-base"
              >
                <span>Khám phá dịch vụ</span>
                <ArrowDownRight className="h-4 w-4" />
              </a>
            </div>

            {/* Key highlights */}
            <div className="mt-10 grid grid-cols-1 gap-3 border-t border-surface-variant/70 pt-7 sm:grid-cols-2">
              {TRUST_STRIP_ITEMS.map((item) => (
                <div key={item} className="flex items-center gap-2.5 text-sm font-medium text-slate-700">
                  <CheckCircle2 className="h-4 w-4 shrink-0 text-primary-container" />
                  <span>{item}</span>
                </div>
              ))}
            </div>
          </div>

          {/* Right column: App preview mockup */}
          <div className="lg:col-span-5">
            <HeroPhoneMockup />
          </div>
        </div>
      </div>
    </section>
  );
}
