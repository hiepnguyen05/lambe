import {
  Bell,
  Brush,
  Calendar,
  Droplets,
  Flower2,
  Home,
  MapPin,
  MessageCircle,
  Navigation,
  Scissors,
  Search,
  ShieldCheck,
  SlidersHorizontal,
  Smile,
  Sparkles,
  Star,
  User,
} from 'lucide-react';

const MINI_CATEGORIES = [
  { label: 'Làm Nail', Icon: Brush },
  { label: 'Da & Spa', Icon: Smile },
  { label: 'Tóc', Icon: Scissors },
  { label: 'Massage', Icon: Flower2 },
  { label: 'Gội đầu', Icon: Droplets },
  { label: 'Makeup', Icon: Sparkles },
  { label: 'Đặt lịch', Icon: Calendar },
  { label: 'An toàn', Icon: ShieldCheck },
] as const;

export function HeroPhoneMockup() {
  return (
    <div className="relative mx-auto w-full max-w-[360px] pb-8 pt-4 sm:max-w-[440px]">
      {/* Ambient luxury glow */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute -inset-6 rounded-full bg-gradient-to-tr from-primary-fixed/45 via-brand-100/40 to-secondary-fixed/50 blur-3xl"
      />

      {/* Floating Card 1: AI Beauty Assistant (positioned cleanly outside top-left) */}
      <div className="animate-lambe-float absolute -left-2 -top-2 z-20 hidden max-w-[196px] rounded-2xl border border-brand-100 bg-white/95 p-3 shadow-elevated backdrop-blur-md xl:-left-10 xl:top-6 xl:block">
        <div className="flex items-center gap-2">
          <span className="flex h-7 w-7 items-center justify-center rounded-xl bg-brand-50 text-primary">
            <Sparkles className="h-4 w-4" />
          </span>
          <div>
            <p className="text-[11px] font-bold text-on-surface">Trợ lý AI Lambe</p>
            <p className="text-[10px] text-primary-container">Gợi ý giá thực tế</p>
          </div>
        </div>
        <p className="mt-1.5 text-[11px] leading-snug text-slate-600">
          “Gói chăm sóc da cấp ẩm 75 phút — từ 280.000đ”
        </p>
      </div>

      {/* Floating Card 2: GPS & SOS Safety (anchored cleanly below bottom-right edge) */}
      <div className="animate-lambe-float-delayed absolute -bottom-1 right-0 z-20 hidden max-w-[218px] rounded-2xl border border-emerald-100 bg-white/95 px-3.5 py-2.5 shadow-elevated backdrop-blur-md sm:block xl:-right-6">
        <div className="flex items-center gap-2.5">
          <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-xl bg-emerald-50 text-emerald-600">
            <Navigation className="h-4 w-4" />
          </span>
          <div>
            <p className="text-[11px] font-bold text-on-surface">Chuyên gia đang tới</p>
            <p className="text-[10px] font-medium text-emerald-600">
              Cách 1,2 km • Bảo vệ SOS bật
            </p>
          </div>
        </div>
      </div>

      {/* Phone Shell */}
      <div className="relative z-10 mx-auto w-[308px] rounded-[42px] border-[8px] border-on-surface bg-surface p-3.5 shadow-2xl sm:w-[324px]">
        {/* Dynamic Notch */}
        <div className="mx-auto mb-3 h-5 w-24 rounded-full bg-on-surface" />

        {/* App Header Bar (Matches Mobile Home Redesign) */}
        <div className="flex items-center justify-between">
          <div className="flex items-center gap-1.5">
            <img src="/lambe-logo.svg" alt="" width={24} height={24} className="h-6 w-6 rounded-md" />
            <div className="inline-flex items-center gap-1 rounded-full border border-surface-variant/70 bg-white px-2.5 py-1 text-[10px] font-semibold text-on-surface shadow-sm">
              <MapPin className="h-3 w-3 text-primary" />
              <span>Quận 1, TP.HCM</span>
            </div>
          </div>
          <div className="flex items-center gap-1.5">
            <div className="relative flex h-7 w-7 items-center justify-center rounded-full bg-white text-slate-600 shadow-sm">
              <Bell className="h-3.5 w-3.5" />
              <span className="absolute right-1.5 top-1.5 h-1.5 w-1.5 rounded-full bg-rose-500" />
            </div>
            <div className="flex h-7 w-7 items-center justify-center rounded-full bg-primary text-[10px] font-bold text-white">
              MA
            </div>
          </div>
        </div>

        {/* Personalized Greeting & Search Pill */}
        <div className="mt-3.5">
          <p className="text-[13px] font-bold text-on-surface">Chào Minh Anh</p>
          <p className="text-[10px] text-slate-500">
            Hôm nay bạn muốn đặt dịch vụ làm đẹp nào?
          </p>
          <div className="mt-2.5 flex items-center justify-between rounded-full border border-surface-variant/60 bg-white py-1.5 pl-3 pr-1.5 shadow-sm">
            <div className="flex items-center gap-1.5 text-[10px] text-slate-400">
              <Search className="h-3.5 w-3.5 text-primary-container" />
              <span>Tìm làm nail, massage, tóc...</span>
            </div>
            <span className="flex h-6 w-6 items-center justify-center rounded-full bg-surface-container-low text-primary">
              <SlidersHorizontal className="h-3 w-3" />
            </span>
          </div>
        </div>

        {/* 4x2 Service Grid */}
        <div className="mt-3.5">
          <div className="mb-2 flex items-center justify-between">
            <span className="text-[11px] font-bold text-on-surface">Dịch vụ tại nhà</span>
            <span className="text-[10px] font-semibold text-primary-container">
              8 danh mục
            </span>
          </div>
          <div className="grid grid-cols-4 gap-1.5">
            {MINI_CATEGORIES.map(({ label, Icon }) => (
              <div
                key={label}
                className="flex flex-col items-center rounded-xl border border-surface-variant/40 bg-white px-1 py-2 text-center shadow-sm"
              >
                <span className="flex h-8 w-8 items-center justify-center rounded-xl bg-primary-fixed/30 text-primary">
                  <Icon className="h-4 w-4" />
                </span>
                <span className="mt-1 text-[9px] font-semibold leading-tight text-slate-700">
                  {label}
                </span>
              </div>
            ))}
          </div>
        </div>

        {/* Nearby Specialists Horizontal Cards */}
        <div className="mt-3.5">
          <div className="mb-2 flex items-center justify-between">
            <span className="text-[11px] font-bold text-on-surface">Chuyên gia gần bạn</span>
            <span className="text-[9px] font-medium text-emerald-600">Sẵn sàng 30 phút</span>
          </div>

          <div className="space-y-2">
            <div className="flex items-center justify-between rounded-2xl border border-surface-variant/40 bg-white p-2.5 shadow-sm">
              <div className="flex items-center gap-2.5">
                <div className="relative flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-secondary-fixed text-xs font-bold text-secondary">
                  TL
                  <span className="absolute bottom-0 right-0 h-2.5 w-2.5 rounded-full border-2 border-white bg-emerald-500" />
                </div>
                <div>
                  <div className="flex items-center gap-1">
                    <span className="text-[11px] font-bold text-on-surface">Thu Linh</span>
                    <Star className="h-3 w-3 fill-amber-400 text-amber-400" />
                    <span className="text-[10px] font-semibold text-slate-700">5.0</span>
                  </div>
                  <p className="text-[9px] text-slate-500">Chăm sóc Da • Massage</p>
                  <p className="text-[9px] font-semibold text-primary-container">
                    từ 250.000đ • 1,2 km
                  </p>
                </div>
              </div>
              <span className="rounded-lg bg-primary-container px-2.5 py-1.5 text-[10px] font-bold text-white">
                Đặt lịch
              </span>
            </div>

            <div className="flex items-center justify-between rounded-2xl border border-surface-variant/40 bg-white p-2.5 shadow-sm">
              <div className="flex items-center gap-2.5">
                <div className="relative flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-brand-100 text-xs font-bold text-primary">
                  NH
                  <span className="absolute bottom-0 right-0 h-2.5 w-2.5 rounded-full border-2 border-white bg-emerald-500" />
                </div>
                <div>
                  <div className="flex items-center gap-1">
                    <span className="text-[11px] font-bold text-on-surface">Ngọc Hân</span>
                    <Star className="h-3 w-3 fill-amber-400 text-amber-400" />
                    <span className="text-[10px] font-semibold text-slate-700">4.9</span>
                  </div>
                  <p className="text-[9px] text-slate-500">Làm Nail • Trang điểm</p>
                  <p className="text-[9px] font-semibold text-primary-container">
                    từ 150.000đ • 1,8 km
                  </p>
                </div>
              </div>
              <span className="rounded-lg bg-brand-50 px-2.5 py-1.5 text-[10px] font-bold text-primary">
                Đặt lịch
              </span>
            </div>
          </div>
        </div>

        {/* Bottom Glass Navigation Bar */}
        <div className="mt-3.5 flex items-center justify-around rounded-2xl border border-surface-variant/50 bg-white/90 py-2 text-slate-400 shadow-sm backdrop-blur-md">
          <Home className="h-4 w-4 text-primary" />
          <Calendar className="h-4 w-4" />
          <Sparkles className="h-4 w-4" />
          <MessageCircle className="h-4 w-4" />
          <User className="h-4 w-4" />
        </div>
      </div>
    </div>
  );
}
