import { Link } from 'react-router-dom';
import { Mail, MapPin, Phone } from 'lucide-react';
import { ROUTES } from '../../../app/routes';
import { LANDING_CONFIG } from '../data/landing-config';

interface LandingFooterProps {
  onOpenDownload?: (source?: 'customer' | 'provider') => void;
}

export function LandingFooter({ onOpenDownload }: LandingFooterProps) {
  return (
    <footer className="border-t border-slate-200/80 bg-slate-50 text-slate-600">
      <div className="landing-container py-12 sm:py-14">
        <div className="grid gap-10 md:grid-cols-2 lg:grid-cols-12">
          <div className="lg:col-span-5">
            <Link to={ROUTES.PUBLIC.HOME} className="inline-flex items-center gap-2.5">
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
                  Home Beauty Booking Platform
                </span>
              </div>
            </Link>
            <p className="mt-4 max-w-sm text-sm leading-relaxed text-slate-500">
              Nền tảng kết nối khách hàng với chuyên gia làm đẹp cá nhân đã kiểm duyệt
              tận nhà. Minh bạch bảng giá, bảo vệ an toàn và thanh toán tiền mặt sau khi
              hoàn thành.
            </p>
          </div>

          <div className="lg:col-span-2">
            <h3 className="text-xs font-bold uppercase tracking-wider text-slate-900">
              Khám phá
            </h3>
            <ul className="mt-3.5 space-y-2.5 text-sm text-slate-500">
              <li>
                <a href="/#dich-vu" className="transition-colors hover:text-[#0f766e]">
                  Danh mục dịch vụ
                </a>
              </li>
              <li>
                <a href="/#quy-trinh" className="transition-colors hover:text-[#0f766e]">
                  Quy trình đặt lịch
                </a>
              </li>
              <li>
                <a href="/#tinh-nang" className="transition-colors hover:text-[#0f766e]">
                  AI &amp; An toàn
                </a>
              </li>
              <li>
                <a href="/#hoi-dap" className="transition-colors hover:text-[#0f766e]">
                  Câu hỏi thường gặp
                </a>
              </li>
            </ul>
          </div>

          <div className="lg:col-span-2">
            <h3 className="text-xs font-bold uppercase tracking-wider text-slate-900">
              Đối tác &amp; Pháp lý
            </h3>
            <ul className="mt-3.5 space-y-2.5 text-sm text-slate-500">
              <li>
                {onOpenDownload ? (
                  <button
                    type="button"
                    onClick={() => onOpenDownload('provider')}
                    className="transition-colors hover:text-[#0f766e]"
                  >
                    Trở thành Chuyên gia
                  </button>
                ) : (
                  <a
                    href="/#tro-thanh-chuyen-gia"
                    className="transition-colors hover:text-[#0f766e]"
                  >
                    Trở thành Chuyên gia
                  </a>
                )}
              </li>
              <li>
                <Link to={ROUTES.PUBLIC.TERMS} className="transition-colors hover:text-[#0f766e]">
                  Điều khoản sử dụng
                </Link>
              </li>
              <li>
                <Link to={ROUTES.PUBLIC.PRIVACY} className="transition-colors hover:text-[#0f766e]">
                  Chính sách bảo mật
                </Link>
              </li>
              <li>
                <Link
                  to={ROUTES.ADMIN.LOGIN}
                  className="transition-colors hover:text-[#0f766e]"
                >
                  Cổng quản trị nội bộ
                </Link>
              </li>
            </ul>
          </div>

          <div className="lg:col-span-3">
            <h3 className="text-xs font-bold uppercase tracking-wider text-slate-900">
              Liên hệ hỗ trợ
            </h3>
            <ul className="mt-3.5 space-y-2.5 text-sm text-slate-500">
              <li className="flex items-start gap-2">
                <MapPin className="mt-0.5 h-4 w-4 shrink-0 text-slate-400" />
                <span>{LANDING_CONFIG.serviceArea}</span>
              </li>
              <li className="flex items-center gap-2">
                <Mail className="h-4 w-4 shrink-0 text-slate-400" />
                <a
                  href={`mailto:${LANDING_CONFIG.supportEmail}`}
                  className="transition-colors hover:text-[#0f766e]"
                >
                  {LANDING_CONFIG.supportEmail}
                </a>
              </li>
              <li className="flex items-center gap-2">
                <Phone className="h-4 w-4 shrink-0 text-slate-400" />
                <span>{LANDING_CONFIG.supportHotline}</span>
              </li>
            </ul>
          </div>
        </div>

        <div className="mt-10 flex flex-col items-center justify-between gap-3 border-t border-slate-200/80 pt-6 text-xs text-slate-400 sm:flex-row">
          <p>© {new Date().getFullYear()} Lambe Home Beauty Platform. Mọi quyền được bảo lưu.</p>
          <p>Nền tảng trung gian kết nối đối tác cá nhân • Thanh toán tiền mặt sau dịch vụ</p>
        </div>
      </div>
    </footer>
  );
}
