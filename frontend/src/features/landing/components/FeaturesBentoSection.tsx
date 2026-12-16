import {
  Bot,
  Camera,
  Lock,
  MessageSquare,
  Navigation,
  RefreshCw,
  ShieldAlert,
  Sparkles,
} from 'lucide-react';

export function FeaturesBentoSection() {
  return (
    <section id="cong-nghe" className="scroll-mt-20 py-16 sm:py-24">
      <div className="landing-container">
        <div className="max-w-2xl">
          <span className="inline-flex items-center gap-1.5 rounded-full bg-secondary-fixed/70 px-3.5 py-1 text-xs font-bold uppercase tracking-wider text-on-secondary-fixed-variant">
            <Sparkles className="h-3.5 w-3.5" />
            <span>Công nghệ bảo vệ &amp; cá nhân hóa</span>
          </span>
          <h2 className="mt-3 text-3xl font-extrabold tracking-tight text-on-surface sm:text-4xl">
            Khác biệt từ Trợ lý AI đến chuẩn An toàn 3 lớp
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-slate-600 sm:text-base">
            Lambe không chỉ là ứng dụng đặt lịch — mọi tương tác đều được hỗ trợ bởi công
            nghệ thực tế giúp bạn chọn đúng dịch vụ và an tâm tuyệt đối khi tiếp đón
            chuyên gia tại nhà.
          </p>
        </div>

        {/* Asymmetric Bento Grid */}
        <div className="mt-10 grid gap-6 lg:grid-cols-12">
          {/* Bento Card 1: AI Beauty Consultant (7 cols) */}
          <div className="relative overflow-hidden rounded-3xl border border-brand-200/70 bg-gradient-to-br from-white via-white to-brand-50/70 p-6 shadow-card sm:p-8 lg:col-span-7">
            <div className="flex items-center gap-2.5">
              <span className="flex h-11 w-11 items-center justify-center rounded-2xl bg-primary text-white shadow-elevated">
                <Bot className="h-5 w-5" />
              </span>
              <div>
                <p className="text-xs font-bold uppercase tracking-wider text-primary-container">
                  AI Consultation
                </p>
                <h3 className="text-xl font-extrabold text-on-surface">
                  Trợ lý AI tư vấn làm đẹp theo dữ liệu thực
                </h3>
              </div>
            </div>

            <p className="mt-4 max-w-xl text-sm leading-relaxed text-slate-600">
              Mô tả làn da, kiểu tóc hoặc sự kiện sắp tới của bạn — Trợ lý AI Lambe phân
              tích nhu cầu và đề xuất trực tiếp thẻ dịch vụ đang hoạt động kèm giá đối
              chiếu thực tế, không gợi ý ảo.
            </p>

            {/* Mini Chat Conversation Preview */}
            <div className="mt-6 space-y-3 rounded-2xl border border-surface-variant/70 bg-surface p-4">
              <div className="ml-auto max-w-[85%] rounded-2xl rounded-tr-sm bg-primary px-4 py-2.5 text-xs text-white sm:text-sm">
                Cuối tuần mình dự tiệc tối, muốn làm móng nhẹ nhàng và trang điểm tự nhiên
                ngân sách khoảng 600k.
              </div>
              <div className="max-w-[92%] rounded-2xl rounded-tl-sm border border-brand-100 bg-white p-3.5 shadow-sm">
                <div className="flex items-center gap-1.5 text-[11px] font-bold text-primary">
                  <Sparkles className="h-3.5 w-3.5" />
                  <span>Lambe AI gợi ý (đã kiểm tra giá hiện hành)</span>
                </div>
                <p className="mt-1.5 text-xs leading-relaxed text-slate-600">
                  Bạn có thể kết hợp 2 dịch vụ được đặt nhiều nhất cho tiệc tối:
                </p>
                <div className="mt-2.5 grid gap-2 sm:grid-cols-2">
                  <div className="rounded-xl border border-brand-100 bg-brand-50/60 px-3 py-2">
                    <p className="text-xs font-bold text-on-surface">Sơn gel chăm sóc móng</p>
                    <p className="text-[11px] font-semibold text-primary-container">
                      Từ 150.000đ • 60 phút
                    </p>
                  </div>
                  <div className="rounded-xl border border-brand-100 bg-brand-50/60 px-3 py-2">
                    <p className="text-xs font-bold text-on-surface">Makeup dự tiệc cá nhân</p>
                    <p className="text-[11px] font-semibold text-primary-container">
                      Từ 350.000đ • 90 phút
                    </p>
                  </div>
                </div>
              </div>
            </div>
          </div>

          {/* Bento Card 2: Order Safety & SOS (5 cols) */}
          <div className="flex flex-col justify-between rounded-3xl border border-rose-200/70 bg-gradient-to-br from-white via-white to-rose-50/50 p-6 shadow-card sm:p-8 lg:col-span-5">
            <div>
              <div className="flex items-center gap-2.5">
                <span className="flex h-11 w-11 items-center justify-center rounded-2xl bg-rose-600 text-white shadow-sm">
                  <ShieldAlert className="h-5 w-5" />
                </span>
                <div>
                  <p className="text-xs font-bold uppercase tracking-wider text-rose-600">
                    Order Safety &amp; SOS
                  </p>
                  <h3 className="text-xl font-extrabold text-on-surface">
                    Bảo vệ an toàn 3 lớp
                  </h3>
                </div>
              </div>

              <p className="mt-4 text-sm leading-relaxed text-slate-600">
                Thiết kế riêng cho đặc thù dịch vụ tận nhà, giúp cả khách hàng và chuyên
                gia đều được bảo vệ xuyên suốt vòng đời đơn hàng.
              </p>
            </div>

            <ul className="mt-6 space-y-3">
              <li className="flex items-start gap-3 rounded-2xl border border-slate-100 bg-white p-3.5 shadow-sm">
                <Lock className="mt-0.5 h-4 w-4 shrink-0 text-primary" />
                <div>
                  <p className="text-xs font-bold text-on-surface">Che địa chỉ trước khi khớp đơn</p>
                  <p className="mt-0.5 text-xs text-slate-500">
                    Địa chỉ chi tiết chỉ hiển thị cho chuyên gia đã chính thức nhận lịch.
                  </p>
                </div>
              </li>
              <li className="flex items-start gap-3 rounded-2xl border border-slate-100 bg-white p-3.5 shadow-sm">
                <Camera className="mt-0.5 h-4 w-4 shrink-0 text-primary" />
                <div>
                  <p className="text-xs font-bold text-on-surface">Lưu bằng chứng trước &amp; sau</p>
                  <p className="mt-0.5 text-xs text-slate-500">
                    Ghi nhận tình trạng thực hiện rõ ràng, hỗ trợ đối soát nếu có khiếu nại.
                  </p>
                </div>
              </li>
              <li className="flex items-start gap-3 rounded-2xl border border-rose-100 bg-rose-50/70 p-3.5">
                <ShieldAlert className="mt-0.5 h-4 w-4 shrink-0 text-rose-600" />
                <div>
                  <p className="text-xs font-bold text-rose-900">Nút SOS khẩn cấp trực tiếp</p>
                  <p className="mt-0.5 text-xs text-rose-800/80">
                    Báo cáo sự cố an toàn kèm định vị &amp; minh chứng tới đội ngũ vận hành.
                  </p>
                </div>
              </li>
            </ul>
          </div>

          {/* Bento Card 3: Real-time GPS & Direct Chat (6 cols) */}
          <div className="rounded-3xl border border-surface-variant/70 bg-white p-6 shadow-card sm:p-7 lg:col-span-6">
            <div className="flex items-start gap-4">
              <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-emerald-50 text-emerald-700">
                <Navigation className="h-5 w-5" />
              </span>
              <div>
                <h3 className="text-lg font-extrabold text-on-surface">
                  Theo dõi GPS thời gian thực &amp; Chat trực tiếp
                </h3>
                <p className="mt-2 text-sm leading-relaxed text-slate-600">
                  Biết chính xác thời điểm chuyên gia đang di chuyển tới nhà. Nhắn tin
                  trực tiếp qua kênh chat nội bộ, gửi ảnh mẫu kiểu tóc/nail yêu thích trước
                  giờ hẹn mà không cần tiết lộ số điện thoại cá nhân sớm.
                </p>
                <div className="mt-4 flex flex-wrap gap-2">
                  <span className="inline-flex items-center gap-1.5 rounded-full bg-emerald-50 px-3 py-1 text-xs font-semibold text-emerald-700">
                    <Navigation className="h-3.5 w-3.5" />
                    Cập nhật vị trí trực tiếp
                  </span>
                  <span className="inline-flex items-center gap-1.5 rounded-full bg-brand-50 px-3 py-1 text-xs font-semibold text-primary">
                    <MessageSquare className="h-3.5 w-3.5" />
                    Gửi ảnh &amp; thẻ dịch vụ
                  </span>
                </div>
              </div>
            </div>
          </div>

          {/* Bento Card 4: Smart Rematch (6 cols) */}
          <div className="rounded-3xl border border-surface-variant/70 bg-white p-6 shadow-card sm:p-7 lg:col-span-6">
            <div className="flex items-start gap-4">
              <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl bg-secondary-fixed/70 text-secondary">
                <RefreshCw className="h-5 w-5" />
              </span>
              <div>
                <h3 className="text-lg font-extrabold text-on-surface">
                  Tự động ghép chuyên gia thay thế (Smart Rematch)
                </h3>
                <p className="mt-2 text-sm leading-relaxed text-slate-600">
                  Nếu chuyên gia bạn chọn bận đột xuất hoặc yêu cầu hết hạn phản hồi, hệ
                  thống Rematch tự động rà soát các chuyên gia cá nhân khả dụng gần địa
                  chỉ của bạn để giữ đúng lịch hẹn mà không phải đặt lại từ đầu.
                </p>
                <div className="mt-4 inline-flex items-center gap-2 rounded-full bg-surface-container-low px-3.5 py-1.5 text-xs font-semibold text-on-surface">
                  Giảm tối đa gián đoạn lịch hẹn giờ cao điểm
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
