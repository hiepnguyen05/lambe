import { Banknote, CalendarCheck, MapPin, Sparkles } from 'lucide-react';
import { HOW_IT_WORKS_STEPS } from '../data/landing-content';

const STEP_ICONS = [Sparkles, MapPin, CalendarCheck, Banknote] as const;

export function HowItWorksSection() {
  return (
    <section
      id="quy-trinh"
      className="scroll-mt-20 border-y border-surface-variant/60 bg-white py-16 sm:py-24"
    >
      <div className="landing-container">
        <div className="mx-auto max-w-2xl text-center">
          <span className="inline-block rounded-full bg-brand-50 px-3.5 py-1 text-xs font-bold uppercase tracking-wider text-primary">
            Trải nghiệm mượt mà
          </span>
          <h2 className="mt-3 text-3xl font-extrabold tracking-tight text-on-surface sm:text-4xl">
            4 bước làm đẹp tận nơi cùng Lambe
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-slate-600 sm:text-base">
            Quy trình minh bạch từ lúc chọn dịch vụ đến khi hoàn thành — không cần di
            chuyển, không chờ đợi tại tiệm, không đặt cọc trước.
          </p>
        </div>

        <div className="relative mt-12 grid gap-6 md:grid-cols-2 lg:grid-cols-4">
          {/* Connecting line on desktop */}
          <div
            aria-hidden="true"
            className="pointer-events-none absolute left-12 right-12 top-11 hidden h-px bg-gradient-to-r from-brand-200 via-primary-fixed to-brand-200 lg:block"
          />

          {HOW_IT_WORKS_STEPS.map((item, idx) => {
            const Icon = STEP_ICONS[idx] ?? Sparkles;
            return (
              <div
                key={item.step}
                className="relative flex flex-col rounded-3xl border border-surface-variant/60 bg-surface p-6 transition-all duration-300 hover:-translate-y-1 hover:border-brand-200 hover:bg-white hover:shadow-elevated"
              >
                <div className="flex items-center justify-between">
                  <div className="relative z-10 flex h-12 w-12 items-center justify-center rounded-2xl bg-primary text-white shadow-elevated">
                    <Icon className="h-5 w-5" />
                  </div>
                  <span className="text-3xl font-extrabold tracking-tight text-brand-200">
                    {item.step}
                  </span>
                </div>

                <h3 className="mt-5 text-lg font-bold text-on-surface">{item.title}</h3>
                <p className="mt-2.5 flex-1 text-sm leading-relaxed text-slate-600">
                  {item.description}
                </p>

                <div className="mt-5 inline-flex w-fit items-center rounded-full bg-brand-50 px-3 py-1 text-[11px] font-semibold text-primary">
                  {item.highlight}
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
}
