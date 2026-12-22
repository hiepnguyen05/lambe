import {
  BadgeCheck,
  Clock,
  MapPin,
  Navigation,
  ShieldCheck,
  Star,
} from 'lucide-react';

const PREVIEW_SPECIALISTS = [
  {
    initials: 'TL',
    name: 'Nguyễn Thu Linh',
    specialty: 'Chăm sóc Da • Massage thư giãn',
    rating: '5.0',
    reviews: '128 đánh giá',
    price: 'Từ 250.000đ',
    distance: '1,2 km',
    verified: true,
  },
  {
    initials: 'NH',
    name: 'Trần Ngọc Hân',
    specialty: 'Làm Nail • Sơn gel nghệ thuật',
    rating: '4.9',
    reviews: '94 đánh giá',
    price: 'Từ 150.000đ',
    distance: '1,8 km',
    verified: true,
  },
  {
    initials: 'MP',
    name: 'Lê Minh Phương',
    specialty: 'Cắt tạo kiểu • Gội dưỡng sinh',
    rating: '4.9',
    reviews: '76 đánh giá',
    price: 'Từ 180.000đ',
    distance: '2,1 km',
    verified: true,
  },
] as const;

export function HeroPhoneMockup() {
  return (
    <div className="rounded-2xl border border-slate-200/90 bg-slate-50 p-4 shadow-lg shadow-slate-200/60 sm:p-5">
      {/* Top Location & Status Bar */}
      <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-200/80 bg-white px-3.5 py-2.5">
        <div className="flex items-center gap-2 text-xs font-semibold text-slate-800">
          <MapPin className="h-4 w-4 text-[#0f766e]" />
          <span>Quận 1, TP. Hồ Chí Minh</span>
        </div>
        <span className="inline-flex items-center gap-1.5 rounded-lg border border-teal-200/70 bg-teal-50 px-2.5 py-1 text-[11px] font-semibold text-[#0f766e]">
          <span className="h-1.5 w-1.5 rounded-full bg-emerald-500" />
          Sẵn sàng nhận lịch
        </span>
      </div>

      {/* Section Label */}
      <div className="mt-4 flex items-center justify-between px-1">
        <p className="text-xs font-bold uppercase tracking-wider text-slate-500">
          Chuyên gia cá nhân gần địa chỉ của bạn
        </p>
        <span className="text-xs font-medium text-slate-400">30–45 phút</span>
      </div>

      {/* Specialist List */}
      <div className="mt-2.5 space-y-2.5">
        {PREVIEW_SPECIALISTS.map((person) => (
          <div
            key={person.name}
            className="flex items-center justify-between gap-3 rounded-xl border border-slate-200/80 bg-white p-3.5 transition-colors hover:border-teal-600/40"
          >
            <div className="flex min-w-0 items-center gap-3">
              <div className="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-full border border-teal-200/70 bg-teal-50 text-xs font-bold text-[#0f766e]">
                {person.initials}
                <span className="absolute bottom-0 right-0 h-2.5 w-2.5 rounded-full bg-emerald-500 ring-2 ring-white" />
              </div>
              <div className="min-w-0">
                <div className="flex items-center gap-1.5">
                  <p className="truncate text-sm font-bold text-slate-900">{person.name}</p>
                  {person.verified && (
                    <BadgeCheck className="h-4 w-4 shrink-0 text-[#0f766e]" />
                  )}
                </div>
                <p className="truncate text-xs text-slate-500">{person.specialty}</p>
                <div className="mt-1 flex flex-wrap items-center gap-x-2.5 gap-y-0.5 text-[11px] text-slate-500">
                  <span className="inline-flex items-center gap-0.5 font-semibold text-slate-700">
                    <Star className="h-3 w-3 fill-amber-400 text-amber-400" />
                    {person.rating}
                  </span>
                  <span>{person.reviews}</span>
                  <span>·</span>
                  <span>{person.distance}</span>
                </div>
              </div>
            </div>

            <div className="shrink-0 text-right">
              <p className="text-xs font-bold text-slate-900">{person.price}</p>
              <span className="mt-1.5 inline-block rounded-lg bg-teal-50 px-2.5 py-1 text-[11px] font-semibold text-[#0f766e]">
                Đặt lịch
              </span>
            </div>
          </div>
        ))}
      </div>

      {/* Live Order Safety & Tracking Footer */}
      <div className="mt-4 grid grid-cols-3 gap-2 rounded-xl border border-slate-200/80 bg-white p-3 text-center">
        <div className="flex flex-col items-center gap-1">
          <Navigation className="h-4 w-4 text-[#0f766e]" />
          <span className="text-[11px] font-semibold text-slate-700">Theo dõi GPS</span>
        </div>
        <div className="flex flex-col items-center gap-1 border-x border-slate-100">
          <ShieldCheck className="h-4 w-4 text-[#0f766e]" />
          <span className="text-[11px] font-semibold text-slate-700">Bảo vệ SOS</span>
        </div>
        <div className="flex flex-col items-center gap-1">
          <Clock className="h-4 w-4 text-[#0f766e]" />
          <span className="text-[11px] font-semibold text-slate-700">Trả tiền mặt</span>
        </div>
      </div>
    </div>
  );
}
