import {
  Bot,
  Camera,
  Lock,
  MessageSquare,
  Navigation,
  RefreshCw,
  ShieldAlert,
} from 'lucide-react';

export function FeaturesBentoSection() {
  return (
    <section id="tinh-nang" className="scroll-mt-16 bg-slate-50 py-16 sm:py-20">
      <div className="landing-container">
        <div className="max-w-2xl">
          <p className="text-xs font-bold uppercase tracking-wider text-[#0f766e]">
            Công nghệ &amp; An toàn
          </p>
          <h2 className="mt-1.5 text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl">
            Tư vấn AI theo dữ liệu thật và chuẩn bảo vệ 3 lớp
          </h2>
          <p className="mt-2 text-sm text-slate-500">
            Mọi tính năng được xây dựng xoay quanh trải nghiệm đặt lịch tận nhà an toàn,
            đúng giá và ít gián đoạn.
          </p>
        </div>

        <div className="mt-10 grid gap-5 lg:grid-cols-2">
          {/* Card 1: AI Consultation */}
          <div className="flex flex-col justify-between rounded-2xl border border-slate-200/80 bg-white p-6 shadow-xs">
            <div>
              <div className="flex items-center gap-3">
                <span className="flex h-10 w-10 items-center justify-center rounded-xl border border-teal-100 bg-teal-50 text-[#0f766e]">
                  <Bot className="h-5 w-5" />
                </span>
                <div>
                  <h3 className="text-base font-bold text-slate-900">
                    Trợ lý AI tư vấn làm đẹp theo danh mục thật
                  </h3>
                  <p className="text-xs text-slate-500">
                    Đối chiếu trực tiếp dịch vụ đang hoạt động &amp; giá hiện hành
                  </p>
                </div>
              </div>

              <p className="mt-4 text-sm leading-relaxed text-slate-600">
                Chỉ cần mô tả nhu cầu, làn da hoặc ngân sách — Trợ lý AI Lambe đề xuất gói
                dịch vụ khớp thực tế trên hệ thống để bạn chọn và đặt lịch ngay.
              </p>
            </div>

            <div className="mt-5 space-y-2.5 rounded-xl border border-slate-200/80 bg-slate-50 p-4">
              <div className="ml-auto max-w-[85%] rounded-xl bg-[#0f766e] px-3.5 py-2 text-xs text-white">
                Cuối tuần mình dự tiệc tối, muốn làm nail nhẹ nhàng và trang điểm tự nhiên
                tầm 600k.
              </div>
              <div className="max-w-[92%] rounded-xl border border-slate-200/80 bg-white p-3">
                <p className="text-[11px] font-semibold text-[#0f766e]">
                  Lambe AI · Đã kiểm tra giá hiện hành
                </p>
                <div className="mt-2 grid gap-2 sm:grid-cols-2">
                  <div className="rounded-lg border border-slate-200/70 bg-slate-50 px-3 py-2">
                    <p className="text-xs font-semibold text-slate-900">Sơn gel chăm sóc móng</p>
                    <p className="text-[11px] text-slate-500">Từ 150.000đ · 60 phút</p>
                  </div>
                  <div className="rounded-lg border border-slate-200/70 bg-slate-50 px-3 py-2">
                    <p className="text-xs font-semibold text-slate-900">Trang điểm dự tiệc</p>
                    <p className="text-[11px] text-slate-500">Từ 350.000đ · 90 phút</p>
                  </div>
                </div>
              </div>
            </div>
          </div>

          {/* Card 2: Order Safety & SOS */}
          <div className="flex flex-col justify-between rounded-2xl border border-slate-200/80 bg-white p-6 shadow-xs">
            <div>
              <div className="flex items-center gap-3">
                <span className="flex h-10 w-10 items-center justify-center rounded-xl border border-rose-100 bg-rose-50 text-rose-600">
                  <ShieldAlert className="h-5 w-5" />
                </span>
                <div>
                  <h3 className="text-base font-bold text-slate-900">
                    An toàn đơn hàng &amp; Hỗ trợ SOS khẩn cấp
                  </h3>
                  <p className="text-xs text-slate-500">
                    Thiết kế riêng cho đặc thù dịch vụ thực hiện tại nhà
                  </p>
                </div>
              </div>

              <p className="mt-4 text-sm leading-relaxed text-slate-600">
                Quy trình kiểm soát quyền riêng tư và bằng chứng minh bạch giúp bảo vệ cả
                khách hàng lẫn chuyên gia xuyên suốt lịch hẹn.
              </p>
            </div>

            <div className="mt-5 space-y-2.5">
              <div className="flex items-start gap-3 rounded-xl border border-slate-200/80 bg-slate-50 p-3">
                <Lock className="mt-0.5 h-4 w-4 shrink-0 text-[#0f766e]" />
                <div>
                  <p className="text-xs font-semibold text-slate-900">
                    Bảo vệ địa chỉ chi tiết trước khi khớp đơn
                  </p>
                  <p className="mt-0.5 text-xs text-slate-500">
                    Chỉ chuyên gia chính thức nhận lịch mới được xem địa chỉ phục vụ.
                  </p>
                </div>
              </div>
              <div className="flex items-start gap-3 rounded-xl border border-slate-200/80 bg-slate-50 p-3">
                <Camera className="mt-0.5 h-4 w-4 shrink-0 text-[#0f766e]" />
                <div>
                  <p className="text-xs font-semibold text-slate-900">
                    Lưu bằng chứng trước &amp; sau dịch vụ
                  </p>
                  <p className="mt-0.5 text-xs text-slate-500">
                    Đối soát rõ ràng tình trạng thực hiện khi phát sinh khiếu nại.
                  </p>
                </div>
              </div>
              <div className="flex items-start gap-3 rounded-xl border border-slate-200/80 bg-slate-50 p-3">
                <ShieldAlert className="mt-0.5 h-4 w-4 shrink-0 text-rose-600" />
                <div>
                  <p className="text-xs font-semibold text-slate-900">
                    Cảnh báo SOS trực tiếp tới đội ngũ vận hành
                  </p>
                  <p className="mt-0.5 text-xs text-slate-500">
                    Gửi tín hiệu khẩn cấp kèm vị trí và chứng cứ ngay trong màn hình đơn.
                  </p>
                </div>
              </div>
            </div>
          </div>

          {/* Card 3: GPS & Direct Chat */}
          <div className="rounded-2xl border border-slate-200/80 bg-white p-6 shadow-xs">
            <div className="flex items-start gap-3.5">
              <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-teal-100 bg-teal-50 text-[#0f766e]">
                <Navigation className="h-5 w-5" />
              </span>
              <div>
                <h3 className="text-base font-bold text-slate-900">
                  Theo dõi GPS thời gian thực &amp; Chat trực tiếp
                </h3>
                <p className="mt-2 text-sm leading-relaxed text-slate-600">
                  Nắm rõ thời điểm chuyên gia đang di chuyển tới nhà. Nhắn tin trực tiếp
                  trên ứng dụng để gửi ảnh mẫu kiểu tóc, mẫu nail hoặc dặn dò chi tiết
                  trước giờ hẹn.
                </p>
                <div className="mt-4 flex flex-wrap gap-2 text-xs font-medium text-slate-600">
                  <span className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-slate-50 px-2.5 py-1">
                    <Navigation className="h-3.5 w-3.5 text-[#0f766e]" />
                    Lộ trình trực tiếp
                  </span>
                  <span className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-slate-50 px-2.5 py-1">
                    <MessageSquare className="h-3.5 w-3.5 text-[#0f766e]" />
                    Gửi ảnh &amp; thẻ dịch vụ
                  </span>
                </div>
              </div>
            </div>
          </div>

          {/* Card 4: Smart Rematch */}
          <div className="rounded-2xl border border-slate-200/80 bg-white p-6 shadow-xs">
            <div className="flex items-start gap-3.5">
              <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-teal-100 bg-teal-50 text-[#0f766e]">
                <RefreshCw className="h-5 w-5" />
              </span>
              <div>
                <h3 className="text-base font-bold text-slate-900">
                  Tự động tìm chuyên gia thay thế (Smart Rematch)
                </h3>
                <p className="mt-2 text-sm leading-relaxed text-slate-600">
                  Nếu chuyên gia bạn chọn bận đột xuất hoặc yêu cầu quá hạn phản hồi, hệ
                  thống tự động tìm chuyên gia cá nhân khả dụng gần địa chỉ của bạn để giữ
                  đúng khung giờ đã đặt.
                </p>
                <p className="mt-4 text-xs font-semibold text-[#0f766e]">
                  Hạn chế gián đoạn lịch hẹn trong khung giờ cao điểm
                </p>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
