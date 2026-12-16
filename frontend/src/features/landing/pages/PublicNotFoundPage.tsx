import { Link } from 'react-router-dom';
import { ArrowLeft } from 'lucide-react';
import { ROUTES } from '../../../app/routes';

export function PublicNotFoundPage() {
  return (
    <div className="flex min-h-screen flex-col items-center justify-center bg-surface px-4 text-center text-on-surface">
      <img src="/lambe-logo.svg" alt="Lambe" width={56} height={56} className="h-14 w-14 rounded-2xl" />
      <p className="mt-5 text-xs font-bold uppercase tracking-widest text-primary-container">
        404 — Không tìm thấy trang
      </p>
      <h1 className="mt-2 text-2xl font-extrabold sm:text-3xl">
        Đường dẫn bạn truy cập không tồn tại
      </h1>
      <p className="mt-2 max-w-md text-sm text-slate-600">
        Hãy quay lại trang chủ Lambe để khám phá dịch vụ làm đẹp tận nơi cùng chuyên gia
        được kiểm duyệt.
      </p>
      <Link
        to={ROUTES.PUBLIC.HOME}
        className="mt-6 inline-flex items-center gap-2 rounded-full bg-primary px-6 py-3 text-sm font-bold text-white shadow-elevated transition-colors hover:bg-primary-container"
      >
        <ArrowLeft className="h-4 w-4" />
        <span>Về trang chủ Lambe</span>
      </Link>
    </div>
  );
}
