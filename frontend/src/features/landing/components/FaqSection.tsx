import { useState } from 'react';
import { ChevronDown, HelpCircle } from 'lucide-react';
import { FAQ_ITEMS } from '../data/landing-content';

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
    <section id="hoi-dap" className="scroll-mt-20 py-16 sm:py-24">
      <div className="landing-container">
        <div className="mx-auto max-w-3xl">
          <div className="text-center">
            <span className="inline-flex items-center gap-1.5 rounded-full bg-brand-50 px-3.5 py-1 text-xs font-bold uppercase tracking-wider text-primary">
              <HelpCircle className="h-3.5 w-3.5" />
              <span>Giải đáp nhanh</span>
            </span>
            <h2 className="mt-3 text-3xl font-extrabold tracking-tight text-on-surface sm:text-4xl">
              Câu hỏi thường gặp
            </h2>
            <p className="mt-3 text-sm text-slate-600 sm:text-base">
              Mọi thông tin quan trọng về đặt lịch, thanh toán tiền mặt, an toàn và quy
              trình tham gia đối tác cá nhân.
            </p>

            {/* Switch tabs */}
            <div className="mt-6 inline-flex rounded-full border border-surface-variant/80 bg-white p-1 shadow-sm">
              <button
                type="button"
                onClick={() => handleGroupChange('customer')}
                className={`rounded-full px-5 py-2 text-xs font-bold transition-all sm:text-sm ${
                  group === 'customer'
                    ? 'bg-primary text-white shadow-sm'
                    : 'text-slate-600 hover:text-primary'
                }`}
              >
                Dành cho Khách hàng
              </button>
              <button
                type="button"
                onClick={() => handleGroupChange('provider')}
                className={`rounded-full px-5 py-2 text-xs font-bold transition-all sm:text-sm ${
                  group === 'provider'
                    ? 'bg-primary text-white shadow-sm'
                    : 'text-slate-600 hover:text-primary'
                }`}
              >
                Dành cho Chuyên gia
              </button>
            </div>
          </div>

          <div className="mt-8 space-y-3">
            {items.map((item) => {
              const isOpen = openId === item.id;
              return (
                <div
                  key={item.id}
                  className={`overflow-hidden rounded-2xl border transition-colors ${
                    isOpen
                      ? 'border-brand-200 bg-white shadow-card'
                      : 'border-surface-variant/60 bg-white/80 hover:border-brand-200/70'
                  }`}
                >
                  <button
                    type="button"
                    onClick={() => setOpenId(isOpen ? '' : item.id)}
                    aria-expanded={isOpen}
                    className="flex w-full items-center justify-between gap-4 px-5 py-4 text-left sm:px-6 sm:py-5"
                  >
                    <span className="text-sm font-bold text-on-surface sm:text-base">
                      {item.question}
                    </span>
                    <ChevronDown
                      className={`h-5 w-5 shrink-0 text-primary transition-transform duration-200 ${
                        isOpen ? 'rotate-180' : ''
                      }`}
                    />
                  </button>
                  {isOpen && (
                    <div className="border-t border-slate-100 px-5 pb-5 pt-3.5 text-sm leading-relaxed text-slate-600 sm:px-6">
                      {item.answer}
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        </div>
      </div>
    </section>
  );
}
