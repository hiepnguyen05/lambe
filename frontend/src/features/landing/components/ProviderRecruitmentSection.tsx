import { ArrowRight, CheckCircle2, QrCode, Sparkles, Wallet } from 'lucide-react';
import {
  PROVIDER_BENEFITS,
  PROVIDER_ONBOARDING_STEPS,
} from '../data/landing-content';

interface ProviderRecruitmentSectionProps {
  onOpenDownload: (source?: 'customer' | 'provider') => void;
}

export function ProviderRecruitmentSection({
  onOpenDownload,
}: ProviderRecruitmentSectionProps) {
  return (
    <section id="tro-thanh-chuyen-gia" className="scroll-mt-20 py-10 sm:py-16">
      <div className="landing-container">
        <div className="relative overflow-hidden rounded-[32px] bg-gradient-to-br from-brand-950 via-primary to-primary-container px-6 py-12 text-white shadow-2xl sm:px-10 sm:py-16 lg:px-14">
          {/* Ambient radial highlights */}
          <div
            aria-hidden="true"
            className="pointer-events-none absolute -right-24 -top-24 h-80 w-80 rounded-full bg-primary-fixed/15 blur-3xl"
          />
          <div
            aria-hidden="true"
            className="pointer-events-none absolute -bottom-24 left-1/3 h-72 w-72 rounded-full bg-secondary-container/15 blur-3xl"
          />

          <div className="relative grid gap-12 lg:grid-cols-12 lg:items-center">
            {/* Left content */}
            <div className="lg:col-span-7">
              <span className="inline-flex items-center gap-1.5 rounded-full border border-white/20 bg-white/10 px-3.5 py-1 text-xs font-bold uppercase tracking-wider text-primary-fixed">
                <Sparkles className="h-3.5 w-3.5" />
                <span>Dành cho Chuyên gia làm đẹp cá nhân</span>
              </span>

              <h2 className="mt-4 text-3xl font-extrabold tracking-tight text-white sm:text-4xl">
                Chủ động lịch làm việc, xây dựng thương hiệu cá nhân cùng Lambe
              </h2>

              <p className="mt-4 max-w-xl text-sm leading-relaxed text-brand-100 sm:text-base">
                Bạn là kỹ thuật viên làm nail, chăm sóc da, makeup, massage hay tạo kiểu
                tóc độc lập? Tham gia Lambe để tiếp cận khách hàng quanh khu vực mà không
                phải gánh chi phí thuê mặt bằng cố định.
              </p>

              <div className="mt-8 grid gap-4 sm:grid-cols-2">
                {PROVIDER_BENEFITS.map((benefit) => (
                  <div
                    key={benefit.title}
                    className="rounded-2xl border border-white/15 bg-white/10 p-4 backdrop-blur-sm"
                  >
                    <div className="flex items-center gap-2 text-sm font-bold text-white">
                      <CheckCircle2 className="h-4 w-4 shrink-0 text-primary-fixed" />
                      <span>{benefit.title}</span>
                    </div>
                    <p className="mt-1.5 text-xs leading-relaxed text-brand-100/90">
                      {benefit.description}
                    </p>
                  </div>
                ))}
              </div>

              <div className="mt-8 flex flex-wrap items-center gap-4">
                <button
                  type="button"
                  onClick={() => onOpenDownload('provider')}
                  className="inline-flex items-center gap-2 rounded-full bg-white px-6 py-3.5 text-sm font-extrabold text-primary shadow-lg transition-all hover:bg-brand-50 focus:outline-none focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-primary"
                >
                  <span>Đăng ký làm Chuyên gia trên App</span>
                  <ArrowRight className="h-4 w-4" />
                </button>
                <div className="inline-flex items-center gap-2 text-xs font-medium text-brand-100">
                  <Wallet className="h-4 w-4 text-primary-fixed" />
                  <span>Hỗ trợ nạp ví nhanh qua SePay QR</span>
                </div>
              </div>
            </div>

            {/* Right column: 3-step onboarding card */}
            <div className="lg:col-span-5">
              <div className="rounded-3xl border border-white/15 bg-white/10 p-6 backdrop-blur-md sm:p-7">
                <div className="flex items-center justify-between border-b border-white/15 pb-4">
                  <div>
                    <p className="text-xs font-semibold uppercase tracking-wider text-primary-fixed">
                      Lộ trình kích hoạt
                    </p>
                    <h3 className="mt-1 text-lg font-bold text-white">
                      3 bước trở thành đối tác cá nhân
                    </h3>
                  </div>
                  <span className="flex h-10 w-10 items-center justify-center rounded-2xl bg-white/15 text-primary-fixed">
                    <QrCode className="h-5 w-5" />
                  </span>
                </div>

                <ol className="mt-5 space-y-5">
                  {PROVIDER_ONBOARDING_STEPS.map((item) => (
                    <li key={item.step} className="flex items-start gap-3.5">
                      <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-primary-fixed text-sm font-extrabold text-on-primary-fixed">
                        {item.step}
                      </span>
                      <div>
                        <p className="text-sm font-bold text-white">{item.title}</p>
                        <p className="mt-1 text-xs leading-relaxed text-brand-100/90">
                          {item.detail}
                        </p>
                      </div>
                    </li>
                  ))}
                </ol>

                <div className="mt-6 rounded-2xl bg-brand-950/50 p-4 text-xs leading-relaxed text-brand-100">
                  <strong className="text-white">Lưu ý phạm vi hiện hành:</strong> Lambe
                  hiện tiếp nhận và thẩm định hồ sơ dành riêng cho{' '}
                  <span className="text-primary-fixed">đối tác cá nhân</span> trực tiếp
                  cung cấp dịch vụ tận nơi.
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
