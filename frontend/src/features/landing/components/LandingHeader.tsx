import { useState } from 'react';
import { Link } from 'react-router-dom';
import { Menu, Smartphone, X } from 'lucide-react';
import { ROUTES } from '../../../app/routes';

interface LandingHeaderProps {
  onOpenDownload: (source?: 'customer' | 'provider') => void;
}

const NAV_LINKS = [
  { href: '#dich-vu', label: 'Dịch vụ' },
  { href: '#quy-trinh', label: 'Quy trình' },
  { href: '#tinh-nang', label: 'Tính năng' },
  { href: '#tro-thanh-chuyen-gia', label: 'Đối tác' },
  { href: '#hoi-dap', label: 'Hỏi đáp' },
] as const;

export function LandingHeader({ onOpenDownload }: LandingHeaderProps) {
  const [mobileOpen, setMobileOpen] = useState(false);

  return (
    <header className="sticky top-0 z-40 w-full border-b border-slate-200/80 bg-white/95 backdrop-blur-md">
      <div className="landing-container flex h-16 items-center justify-between">
        <Link
          to={ROUTES.PUBLIC.HOME}
          onClick={() => window.scrollTo({ top: 0, behavior: 'smooth' })}
          className="flex items-center gap-2.5 rounded-lg focus:outline-none focus-visible:ring-2 focus-visible:ring-[#0f766e]/40"
        >
          <img
            src="/lambe-logo.svg"
            alt="Lambe"
            width={36}
            height={36}
            className="h-9 w-9 rounded-xl object-contain"
          />
          <div className="leading-tight">
            <span className="block text-lg font-extrabold tracking-tight text-[#0f766e]">
              Lambe
            </span>
            <span className="block text-[11px] font-medium text-slate-400">
              Home Beauty Booking
            </span>
          </div>
        </Link>

        <nav className="hidden items-center gap-7 md:flex" aria-label="Điều hướng chính">
          {NAV_LINKS.map((item) => (
            <a
              key={item.href}
              href={item.href}
              className="text-sm font-medium text-slate-600 transition-colors hover:text-slate-900"
            >
              {item.label}
            </a>
          ))}
        </nav>

        <div className="hidden items-center gap-2.5 md:flex">
          <button
            type="button"
            onClick={() => onOpenDownload('provider')}
            className="rounded-xl px-3.5 py-2 text-sm font-medium text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-900"
          >
            Đăng ký Chuyên gia
          </button>
          <button
            type="button"
            onClick={() => onOpenDownload('customer')}
            className="inline-flex items-center gap-2 rounded-xl bg-[#0f766e] px-4 py-2 text-sm font-medium text-white shadow-sm transition-colors hover:bg-[#0d635c] focus:outline-none focus-visible:ring-2 focus-visible:ring-[#0f766e]/40 focus-visible:ring-offset-2"
          >
            <Smartphone className="h-4 w-4" />
            <span>Tải ứng dụng</span>
          </button>
        </div>

        <button
          type="button"
          onClick={() => setMobileOpen((prev) => !prev)}
          aria-expanded={mobileOpen}
          aria-label={mobileOpen ? 'Đóng menu điều hướng' : 'Mở menu điều hướng'}
          className="inline-flex h-9 w-9 items-center justify-center rounded-xl border border-slate-200 bg-white text-slate-600 transition-colors hover:bg-slate-50 md:hidden"
        >
          {mobileOpen ? <X className="h-4 w-4" /> : <Menu className="h-4 w-4" />}
        </button>
      </div>

      {mobileOpen && (
        <div className="border-t border-slate-200/80 bg-white md:hidden">
          <div className="landing-container flex flex-col gap-1 py-3">
            {NAV_LINKS.map((item) => (
              <a
                key={item.href}
                href={item.href}
                onClick={() => setMobileOpen(false)}
                className="rounded-xl px-3 py-2 text-sm font-medium text-slate-700 transition-colors hover:bg-slate-100 hover:text-slate-900"
              >
                {item.label}
              </a>
            ))}
            <div className="mt-2 flex flex-col gap-2 border-t border-slate-100 pt-3">
              <button
                type="button"
                onClick={() => {
                  setMobileOpen(false);
                  onOpenDownload('customer');
                }}
                className="inline-flex w-full items-center justify-center gap-2 rounded-xl bg-[#0f766e] px-4 py-2.5 text-sm font-medium text-white shadow-sm"
              >
                <Smartphone className="h-4 w-4" />
                <span>Tải ứng dụng Lambe</span>
              </button>
              <button
                type="button"
                onClick={() => {
                  setMobileOpen(false);
                  onOpenDownload('provider');
                }}
                className="w-full rounded-xl border border-slate-200 bg-white px-4 py-2.5 text-sm font-medium text-slate-700"
              >
                Đăng ký làm Chuyên gia cá nhân
              </button>
            </div>
          </div>
        </div>
      )}
    </header>
  );
}
