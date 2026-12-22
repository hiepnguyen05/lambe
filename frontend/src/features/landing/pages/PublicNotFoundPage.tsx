import { Link } from 'react-router-dom';
import { ArrowLeft } from 'lucide-react';
import { ROUTES } from '../../../app/routes';

export function PublicNotFoundPage() {
  return (
    <div className="flex min-h-screen flex-col items-center justify-center bg-slate-50 px-4 text-center text-slate-800">
      <div className="w-full max-w-md rounded-2xl border border-slate-200/80 bg-white p-8 shadow-sm">
        <img
          src="/lambe-logo.svg"
          alt="Lambe"
          width={48}
          height={48}
          className="mx-auto h-12 w-12 rounded-xl"
        />
        <p className="mt-4 text-xs font-semibold uppercase tracking-wider text-[#0f766e]">
          404 · Không tìm thấy trang
        </p>
        <h1 className="mt-1.5 text-xl font-bold text-slate-900">
          Đường dẫn bạn truy cập không tồn tại
        </h1>
        <p className="mt-2 text-sm text-slate-500">
          Quay lại trang chủ Lambe để xem danh mục dịch vụ làm đẹp tận nơi.
        </p>
        <Link
          to={ROUTES.PUBLIC.HOME}
          className="mt-6 inline-flex items-center gap-2 rounded-xl bg-[#0f766e] px-5 py-2.5 text-sm font-medium text-white transition-colors hover:bg-[#0d635c]"
        >
          <ArrowLeft className="h-4 w-4" />
          <span>Về trang chủ Lambe</span>
        </Link>
      </div>
    </div>
  );
}
