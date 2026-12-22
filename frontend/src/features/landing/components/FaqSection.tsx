import { useState } from 'react';
import { ChevronDown } from 'lucide-react';
import { FAQ_ITEMS } from '../data/landing-content';
import { LANDING_CONFIG } from '../data/landing-config';

export function FaqSection() {
  const [group, setGroup] = useState<'customer' | 'provider'>('customer');
  const [openId, setOpenId] = useState<string>(FAQ_ITEMS[0]?.id ?? '');

  const items = FAQ_ITEMS.filter((item) => item.group === group);

  const handleGroupChange = (nextGroup: 'customer' | 'provider') => {
    setGroup(nextGroup);
    const first = FAQ_ITEMS.find((item) => item.group === nextGroup);
    if (first) setOpenId(first.id);
  };

  return (
    <section
      id="hoi-dap"
      className="scroll-mt-16 border-t border-slate-200/80 bg-white py-16 sm:py-20"
    >
      <div className="landing-container">
        <div className="grid gap-10 lg:grid-cols-12">
          {/* Left column: Heading + tabs */}
          <div className="lg:col-span-4">
            <p className="text-xs font-bold uppercase tracking-wider text-[#0f766e]">
              Giải đáp nhanh
            </p>
            <h2 className="mt-1.5 text-2xl font-bold tracking-tight text-slate-900 sm:text-3xl">
              Câu hỏi thường gặp
            </h2>
            <p className="mt-2.5 text-sm leading-relaxed text-slate-500">
              Thông tin về thanh toán tiền mặt, bảo vệ an toàn tại nhà và quy trình tham
              gia đối tác cá nhân.
            </p>

            <div className="mt-5 inline-flex rounded-xl border border-slate-200 bg-slate-50 p-1">
              <button
                type="button"
                onClick={() => handleGroupChange('customer')}
                className={`rounded-lg px-3.5 py-2 text-xs font-semibold transition-colors ${
                  group === 'customer'
                    ? 'bg-[#0f766e] text-white shadow-xs'
                    : 'text-slate-600 hover:text-slate-900'
                }`}
              >
                Khách hàng
              </button>
              <button
                type="button"
                onClick={() => handleGroupChange('provider')}
                className={`rounded-lg px-3.5 py-2 text-xs font-semibold transition-colors ${
                  group === 'provider'
                    ? 'bg-[#0f766e] text-white shadow-xs'
                    : 'text-slate-600 hover:text-slate-900'
                }`}
              >
                Chuyên gia
              </button>
            </div>

            <p className="mt-6 text-xs text-slate-400">
              Cần hỗ trợ thêm? Liên hệ{' '}
              <a
                href={`mailto:${LANDING_CONFIG.supportEmail}`}
                className="font-medium text-[#0f766e] hover:underline"
              >
                {LANDING_CONFIG.supportEmail}
              </a>
            </p>
          </div>

          {/* Right column: Clean divided accordion */}
          <div className="lg:col-span-8">
            <div className="divide-y divide-slate-200/80 overflow-hidden rounded-2xl border border-slate-200/80 bg-white">
              {items.map((item) => {
                const isOpen = openId === item.id;
                return (
                  <div key={item.id}>
                    <button
                      type="button"
                      onClick={() => setOpenId(isOpen ? '' : item.id)}
                      aria-expanded={isOpen}
                      className="flex w-full items-center justify-between gap-4 px-5 py-4 text-left transition-colors hover:bg-slate-50/80 sm:px-6"
                    >
                      <span className="text-sm font-semibold text-slate-900">
                        {item.question}
                      </span>
                      <ChevronDown
                        className={`h-4 w-4 shrink-0 text-slate-400 transition-transform duration-200 ${
                          isOpen ? 'rotate-180 text-[#0f766e]' : ''
                        }`}
                      />
                    </button>
                    {isOpen && (
                      <div className="px-5 pb-5 text-sm leading-relaxed text-slate-600 sm:px-6">
                        {item.answer}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
