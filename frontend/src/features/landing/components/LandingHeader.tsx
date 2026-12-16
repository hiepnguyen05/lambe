import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { Menu, Smartphone, X } from 'lucide-react';
import { ROUTES } from '../../../app/routes';

interface LandingHeaderProps {
  onOpenDownload: (source?: 'customer' | 'provider') => void;
}

const NAV_LINKS = [
  { href: '#dich-vu', label: 'Dịch vụ' },
  { href: '#quy-trinh', label: 'Cách hoạt động' },
  { href: '#cong-nghe', label: 'AI & An toàn' },
  { href: '#tro-thanh-chuyen-gia', label: 'Trở thành Chuyên gia' },
  { href: '#hoi-dap', label: 'Hỏi đáp' },
] as const;

export function LandingHeader({ onOpenDownload }: LandingHeaderProps) {
  const [mobileOpen, setMobileOpen] = useState(false);
  const [scrolled, setScrolled] = useState(false);

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 12);
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  }, []);

  return (
    <header
      className={`sticky top-0 z-40 w-full transition-all duration-300 ${
        scrolled
          ? 'border-b border-surface-variant/60 bg-white/85 shadow-sm backdrop-blur-xl'
          : 'border-b border-transparent bg-surface/80 backdrop-blur-md'
      }`}
    >
      <div className="landing-container flex h-16 items-center justify-between sm:h-20">
        <Link
          to={ROUTES.PUBLIC.HOME}
          onClick={() => window.scrollTo({ top: 0, behavior: 'smooth' })}
          className="flex items-center gap-2.5 focus:outline-none focus-visible:ring-2 focus-visible:ring-primary rounded-xl"
        >
          <img
            src="/lambe-logo.svg"
            alt="Lambe"
            width={38}
            height={38}
            className="h-9 w-9 rounded-xl"
          />
          <div className="flex flex-col leading-none">
            <span className="text-lg font-extrabold tracking-tight text-on-surface">
              Lambe
            </span>
            <span className="text-[11px] font-medium text-primary-container">
              Làm đẹp tận nơi
            </span>
          </div>
        </Link>

        <nav className="hidden items-center gap-7 lg:flex" aria-label="Điều hướng chính">
          {NAV_LINKS.map((item) => (
            <a
              key={item.href}
              href={item.href}
              className="text-sm font-semibold text-slate-600 transition-colors hover:text-primary"
            >
              {item.label}
            </a>
          ))}
        </nav>

        <div className="hidden items-center gap-3 lg:flex">
          <button
            type="button"
            onClick={() => onOpenDownload('provider')}
            className="rounded-full px-4 py-2 text-sm font-semibold text-primary transition-colors hover:bg-brand-50"
          >
            Đăng ký Chuyên gia
          </button>
          <button
            type="button"
            onClick={() => onOpenDownload('customer')}
            className="inline-flex items-center gap-2 rounded-full bg-primary px-5 py-2.5 text-sm font-semibold text-white shadow-elevated transition-all hover:bg-primary-container focus:outline-none focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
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
          className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-slate-200 bg-white text-slate-700 transition-colors hover:bg-slate-50 lg:hidden"
        >
          {mobileOpen ? <X className="h-5 w-5" /> : <Menu className="h-5 w-5" />}
        </button>
      </div>

      {mobileOpen && (
        <div className="border-t border-surface-variant/60 bg-white/95 backdrop-blur-xl lg:hidden">
          <div className="landing-container flex flex-col gap-1 py-4">
            {NAV_LINKS.map((item) => (
              <a
                key={item.href}
                href={item.href}
                onClick={() => setMobileOpen(false)}
                className="rounded-xl px-3 py-2.5 text-sm font-semibold text-slate-700 transition-colors hover:bg-brand-50 hover:text-primary"
              >
                {item.label}
              </a>
            ))}
            <div className="mt-3 flex flex-col gap-2 border-t border-slate-100 pt-3">
              <button
                type="button"
                onClick={() => {
                  setMobileOpen(false);
                  onOpenDownload('customer');
                }}
                className="inline-flex w-full items-center justify-center gap-2 rounded-full bg-primary px-5 py-3 text-sm font-semibold text-white shadow-elevated"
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
                className="w-full rounded-full border border-primary/20 bg-brand-50 px-5 py-2.5 text-sm font-semibold text-primary"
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
