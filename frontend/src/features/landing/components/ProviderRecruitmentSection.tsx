import { ArrowRight, CheckCircle2, Wallet } from 'lucide-react';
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
    <section
      id="tro-thanh-chuyen-gia"
      className="scroll-mt-16 border-y border-slate-200/80 bg-white py-16 sm:py-20"
    >
      <div className="landing-container">
        <div className="rounded-2xl border border-slate-800 bg-slate-900 p-6 text-white shadow-lg sm:p-10 lg:p-12">
          <div className="grid gap-10 lg:grid-cols-12 lg:items-start">
            {/* Left Column */}
            <div className="lg:col-span-7">
              <p className="text-xs font-bold uppercase tracking-wider text-teal-400">
                Dành cho Chuyên gia cá nhân
              </p>

              <h2 className="mt-2 text-2xl font-bold tracking-tight text-white sm:text-3xl">
                Chủ động lịch làm việc và mở rộng tệp khách hàng quanh khu vực
              </h2>

              <p className="mt-3 max-w-xl text-sm leading-relaxed text-slate-300">
                Lambe kết nối trực tiếp kỹ thuật viên làm nail, chăm sóc da, makeup,
                massage và tạo kiểu tóc cá nhân với khách hàng lân cận mà không tốn chi
                phí thuê mặt bằng cố định.
              </p>

              <div className="mt-7 grid gap-4 sm:grid-cols-2">
                {PROVIDER_BENEFITS.map((benefit) => (
                  <div
                    key={benefit.title}
                    className="rounded-xl border border-slate-800 bg-slate-800/60 p-4"
                  >
                    <div className="flex items-start gap-2.5">
                      <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-teal-400" />
                      <div>
                        <p className="text-sm font-semibold text-white">{benefit.title}</p>
                        <p className="mt-1 text-xs leading-relaxed text-slate-400">
                          {benefit.description}
                        </p>
                      </div>
                    </div>
                  </div>
                ))}
              </div>

              <div className="mt-7 flex flex-wrap items-center gap-4">
                <button
                  type="button"
                  onClick={() => onOpenDownload('provider')}
                  className="inline-flex items-center gap-2 rounded-xl bg-[#0f766e] px-5 py-3 text-sm font-semibold text-white shadow-sm transition-colors hover:bg-[#115e59]"
                >
                  <span>Đăng ký làm Chuyên gia trên App</span>
                  <ArrowRight className="h-4 w-4" />
                </button>
                <span className="inline-flex items-center gap-2 text-xs text-slate-400">
                  <Wallet className="h-4 w-4 text-teal-400" />
                  Nạp ví đối tác nhanh qua chuyển khoản SePay QR
                </span>
              </div>
            </div>

            {/* Right Column: 3-step onboarding */}
            <div className="lg:col-span-5">
              <div className="rounded-xl border border-slate-800 bg-slate-800/50 p-6">
                <p className="text-xs font-bold uppercase tracking-wider text-teal-400">
                  Quy trình kích hoạt
                </p>
                <h3 className="mt-1 text-base font-bold text-white">
                  3 bước tham gia đối tác cá nhân
                </h3>

                <ol className="mt-5 space-y-4">
                  {PROVIDER_ONBOARDING_STEPS.map((item) => (
                    <li key={item.step} className="flex items-start gap-3">
                      <span className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg bg-[#0f766e] text-xs font-bold text-white">
                        {item.step}
                      </span>
                      <div>
                        <p className="text-sm font-semibold text-white">{item.title}</p>
                        <p className="mt-0.5 text-xs leading-relaxed text-slate-400">
                          {item.detail}
                        </p>
                      </div>
                    </li>
                  ))}
                </ol>

                <div className="mt-6 rounded-lg border border-slate-700/80 bg-slate-900/70 p-3.5 text-xs leading-relaxed text-slate-400">
                  <span className="font-semibold text-slate-200">Phạm vi hiện hành:</span>{' '}
                  Lambe tiếp nhận và thẩm định hồ sơ cho đối tác cá nhân trực tiếp thực
                  hiện dịch vụ tận nơi.
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
