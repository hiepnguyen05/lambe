import { Banknote, CalendarCheck, MapPin, Sparkles } from 'lucide-react';
import { HOW_IT_WORKS_STEPS } from '../data/landing-content';

const STEP_ICONS = [Sparkles, MapPin, CalendarCheck, Banknote] as const;

export function HowItWorksSection() {
  return (
    <section
      id="quy-trinh"
      className="scroll-mt-16 border-y border-slate-200/80 bg-white py-16 sm:py-20"
    >
      <div className="landing-container">
        <div className="max-w-2xl">
          <p className="text-xs font-bold uppercase tracking-wider text-[#0f766e]">
            Quy trình đặt lịch
          </p>
          <h2 className="mt-1.5 text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl">
            4 bước làm đẹp tận nơi đơn giản và minh bạch
          </h2>
          <p className="mt-2 text-sm text-slate-500">
            Rõ ràng từ lúc chọn dịch vụ, theo dõi chuyên gia di chuyển cho đến khi nghiệm
            thu và thanh toán tiền mặt.
          </p>
        </div>

        <div className="mt-10 grid gap-5 sm:grid-cols-2 lg:grid-cols-4">
          {HOW_IT_WORKS_STEPS.map((item, idx) => {
            const Icon = STEP_ICONS[idx] ?? Sparkles;
            return (
              <div
                key={item.step}
                className="flex flex-col rounded-2xl border border-slate-200/80 bg-slate-50/70 p-5"
              >
                <div className="flex items-center justify-between">
                  <span className="flex h-10 w-10 items-center justify-center rounded-xl border border-teal-100 bg-teal-50 text-[#0f766e]">
                    <Icon className="h-4.5 w-4.5" />
                  </span>
                  <span className="rounded-lg border border-slate-200 bg-white px-2 py-0.5 text-xs font-bold text-slate-500">
                    Bước {item.step}
                  </span>
                </div>

                <h3 className="mt-4 text-base font-bold text-slate-900">{item.title}</h3>
                <p className="mt-2 flex-1 text-sm leading-relaxed text-slate-600">
                  {item.description}
                </p>

                <p className="mt-4 border-t border-slate-200/70 pt-3 text-xs font-semibold text-[#0f766e]">
                  {item.highlight}
                </p>
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
}
