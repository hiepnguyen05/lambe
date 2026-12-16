import { Award, BadgeCheck, Camera, ShieldCheck } from 'lucide-react';
import { TRUST_VERIFICATION_PILLARS } from '../data/landing-content';

const PILLAR_ICONS = [BadgeCheck, Award, Camera, ShieldCheck] as const;

export function TrustVerificationSection() {
  return (
    <section className="py-16 sm:py-24">
      <div className="landing-container">
        <div className="mx-auto max-w-2xl text-center">
          <span className="inline-block rounded-full bg-brand-50 px-3.5 py-1 text-xs font-bold uppercase tracking-wider text-primary">
            Chuẩn kiểm duyệt Lambe
          </span>
          <h2 className="mt-3 text-3xl font-extrabold tracking-tight text-on-surface sm:text-4xl">
            An tâm tuyệt đối trong từng lịch hẹn tại nhà
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-slate-600 sm:text-base">
            Khác với việc tự tìm thợ trôi nổi trên mạng xã hội, mọi chuyên gia và mức giá
            hiển thị trên Lambe đều đi qua 4 vòng kiểm soát chất lượng.
          </p>
        </div>

        <div className="mt-12 grid gap-6 sm:grid-cols-2 lg:grid-cols-4">
          {TRUST_VERIFICATION_PILLARS.map((pillar, idx) => {
            const Icon = PILLAR_ICONS[idx] ?? ShieldCheck;
            return (
              <div
                key={pillar.title}
                className="landing-card flex flex-col justify-between p-6 hover:-translate-y-1 hover:border-brand-200 hover:shadow-elevated"
              >
                <div>
                  <div className="flex items-center justify-between">
                    <span className="flex h-12 w-12 items-center justify-center rounded-2xl bg-brand-50 text-primary">
                      <Icon className="h-6 w-6" />
                    </span>
                    <span className="rounded-full bg-surface-container-low px-3 py-1 text-[11px] font-bold text-primary">
                      {pillar.metric}
                    </span>
                  </div>
                  <p className="mt-5 text-[11px] font-bold uppercase tracking-wider text-secondary">
                    {pillar.subtitle}
                  </p>
                  <h3 className="mt-1 text-base font-extrabold text-on-surface">
                    {pillar.title}
                  </h3>
                  <p className="mt-2.5 text-sm leading-relaxed text-slate-600">
                    {pillar.description}
                  </p>
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
}
