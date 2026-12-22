import { Award, BadgeCheck, Camera, ShieldCheck } from 'lucide-react';
import { TRUST_VERIFICATION_PILLARS } from '../data/landing-content';

const PILLAR_ICONS = [BadgeCheck, Award, Camera, ShieldCheck] as const;

export function TrustVerificationSection() {
  return (
    <section className="bg-slate-50 py-16 sm:py-20">
      <div className="landing-container">
        <div className="max-w-2xl">
          <p className="text-xs font-bold uppercase tracking-wider text-[#0f766e]">
            Tiêu chuẩn kiểm duyệt
          </p>
          <h2 className="mt-1.5 text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl">
            4 vòng kiểm soát chất lượng cho mọi lịch hẹn
          </h2>
          <p className="mt-2 text-sm text-slate-500">
            Mỗi chuyên gia và bảng giá hiển thị trên nền tảng đều được đội ngũ vận hành
            Lambe thẩm định trước khi tiếp nhận đơn.
          </p>
        </div>

        <div className="mt-8 overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-xs">
          <div className="grid divide-y divide-slate-200/80 sm:grid-cols-2 sm:divide-y-0 lg:grid-cols-4 lg:divide-x">
            {TRUST_VERIFICATION_PILLARS.map((pillar, idx) => {
              const Icon = PILLAR_ICONS[idx] ?? ShieldCheck;
              return (
                <div
                  key={pillar.title}
                  className={`p-6 ${
                    idx >= 2 ? 'sm:border-t sm:border-slate-200/80 lg:border-t-0' : ''
                  } ${idx % 2 === 1 ? 'sm:border-l sm:border-slate-200/80 lg:border-l' : ''}`}
                >
                  <div className="flex items-center justify-between">
                    <span className="flex h-10 w-10 items-center justify-center rounded-xl border border-teal-100 bg-teal-50 text-[#0f766e]">
                      <Icon className="h-5 w-5" />
                    </span>
                    <span className="rounded-md bg-slate-100 px-2 py-0.5 text-[11px] font-semibold text-slate-600">
                      {pillar.metric}
                    </span>
                  </div>
                  <h3 className="mt-4 text-sm font-bold text-slate-900">{pillar.title}</h3>
                  <p className="mt-2 text-xs leading-relaxed text-slate-500">
                    {pillar.description}
                  </p>
                </div>
              );
            })}
          </div>
        </div>
      </div>
    </section>
  );
}
