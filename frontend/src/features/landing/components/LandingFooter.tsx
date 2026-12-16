import { Link } from 'react-router-dom';
import { Mail, MapPin, Phone, ShieldCheck } from 'lucide-react';
import { ROUTES } from '../../../app/routes';
import { LANDING_CONFIG } from '../data/landing-config';

interface LandingFooterProps {
  onOpenDownload?: (source?: 'customer' | 'provider') => void;
}

export function LandingFooter({ onOpenDownload }: LandingFooterProps) {
  return (
    <footer className="border-t border-surface-variant/60 bg-white text-slate-600">
      <div className="landing-container py-14 sm:py-16">
        <div className="grid gap-10 md:grid-cols-2 lg:grid-cols-12">
          <div className="lg:col-span-5">
            <Link to={ROUTES.PUBLIC.HOME} className="inline-flex items-center gap-2.5">
              <img
                src="/lambe-logo.svg"
                alt="Lambe"
                width={38}
                height={38}
                className="h-9 w-9 rounded-xl"
              />
              <div>
                <span className="block text-lg font-extrabold tracking-tight text-on-surface">
                  Lambe
                </span>
                <span className="block text-xs font-medium text-primary-container">
                  Beauty Booking Platform
                </span>
              </div>
            </Link>
            <p className="mt-4 max-w-md text-sm leading-relaxed text-slate-600">
              Nền tảng kết nối khách hàng với chuyên gia làm đẹp cá nhân đã kiểm duyệt
              tận nhà. Minh bạch bảng giá, an toàn với công nghệ GPS/SOS và thanh toán
              tiền mặt sau khi hài lòng.
            </p>
            <div className="mt-5 inline-flex items-center gap-2 rounded-full border border-brand-100 bg-brand-50 px-3.5 py-1.5 text-xs font-semibold text-primary">
              <ShieldCheck className="h-4 w-4 shrink-0" />
              <span>Lambe là nền tảng kết nối — chuyên gia trực tiếp phục vụ</span>
            </div>
          </div>

          <div className="lg:col-span-2">
            <h3 className="text-xs font-bold uppercase tracking-wider text-on-surface">
              Khám phá
            </h3>
            <ul className="mt-4 space-y-2.5 text-sm">
              <li>
                <a href="/#dich-vu" className="transition-colors hover:text-primary">
                  Danh mục dịch vụ
                </a>
              </li>
              <li>
                <a href="/#quy-trinh" className="transition-colors hover:text-primary">
                  Cách hoạt động
                </a>
              </li>
              <li>
                <a href="/#cong-nghe" className="transition-colors hover:text-primary">
                  Trợ lý AI & An toàn
                </a>
              </li>
              <li>
                <a href="/#hoi-dap" className="transition-colors hover:text-primary">
                  Câu hỏi thường gặp
                </a>
              </li>
            </ul>
          </div>

          <div className="lg:col-span-2">
            <h3 className="text-xs font-bold uppercase tracking-wider text-on-surface">
              Đối tác & Pháp lý
            </h3>
            <ul className="mt-4 space-y-2.5 text-sm">
              <li>
                {onOpenDownload ? (
                  <button
                    type="button"
                    onClick={() => onOpenDownload('provider')}
                    className="transition-colors hover:text-primary"
                  >
                    Trở thành Chuyên gia
                  </button>
                ) : (
                  <a href="/#tro-thanh-chuyen-gia" className="transition-colors hover:text-primary">
                    Trở thành Chuyên gia
                  </a>
                )}
              </li>
              <li>
                <Link to={ROUTES.PUBLIC.TERMS} className="transition-colors hover:text-primary">
                  Điều khoản sử dụng
                </Link>
              </li>
              <li>
                <Link to={ROUTES.PUBLIC.PRIVACY} className="transition-colors hover:text-primary">
                  Chính sách bảo mật
                </Link>
              </li>
              <li>
                <Link
                  to={ROUTES.ADMIN.LOGIN}
                  className="text-slate-500 transition-colors hover:text-primary"
                >
                  Cổng vận hành nội bộ
                </Link>
              </li>
            </ul>
          </div>

          <div className="lg:col-span-3">
            <h3 className="text-xs font-bold uppercase tracking-wider text-on-surface">
              Liên hệ hỗ trợ
            </h3>
            <ul className="mt-4 space-y-3 text-sm">
              <li className="flex items-start gap-2.5">
                <MapPin className="mt-0.5 h-4 w-4 shrink-0 text-primary-container" />
                <span>Khu vực phục vụ: {LANDING_CONFIG.serviceArea}</span>
              </li>
              <li className="flex items-center gap-2.5">
                <Mail className="h-4 w-4 shrink-0 text-primary-container" />
                <a
                  href={`mailto:${LANDING_CONFIG.supportEmail}`}
                  className="transition-colors hover:text-primary"
                >
                  {LANDING_CONFIG.supportEmail}
                </a>
              </li>
              <li className="flex items-center gap-2.5">
                <Phone className="h-4 w-4 shrink-0 text-primary-container" />
                <span>Hotline hỗ trợ: {LANDING_CONFIG.supportHotline}</span>
              </li>
            </ul>
          </div>
        </div>

        <div className="mt-12 flex flex-col items-center justify-between gap-4 border-t border-slate-100 pt-6 text-xs text-slate-500 sm:flex-row">
          <p>© {new Date().getFullYear()} Lambe Beauty Booking. Mọi quyền được bảo lưu.</p>
          <p>Thanh toán tiền mặt sau dịch vụ • Tiếp nhận đối tác cá nhân đã thẩm định</p>
        </div>
      </div>
    </footer>
  );
}
