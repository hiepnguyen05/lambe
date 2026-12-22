import { randomBytes } from 'node:crypto';
import type { SePayPaymentGateway } from '../../../infrastructure/payment/sepay-payment.gateway';

export function renderSePayCheckoutPage(
  checkout: ReturnType<SePayPaymentGateway['createCheckout']>,
) {
  const nonce = randomBytes(18).toString('base64');
  const fields = Object.entries(checkout.fields)
    .map(
      ([name, value]) =>
        `<input type="hidden" name="${escapeHtml(name)}" value="${escapeHtml(String(value))}">`,
    )
    .join('');
  const action = escapeHtml(checkout.checkoutUrl);
  return {
    contentSecurityPolicy: `default-src 'none'; form-action ${new URL(checkout.checkoutUrl).origin}; script-src 'nonce-${nonce}'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'`,
    html: `<!doctype html><html lang="vi"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Chuyển đến SePay</title><style>body{font-family:system-ui,sans-serif;display:grid;place-items:center;min-height:100vh;margin:0;color:#134e4a}button{padding:12px 20px;border:0;background:#0f766e;color:#fff;border-radius:6px}</style></head><body><form id="sepay-checkout" method="post" action="${action}">${fields}<button type="submit">Tiếp tục thanh toán</button></form><script nonce="${nonce}">document.getElementById('sepay-checkout').submit();</script></body></html>`,
  };
}

export function renderSePayReturnPage(
  result: 'success' | 'error' | 'cancel',
  topUpId?: string,
): {
  html: string;
  contentSecurityPolicy: string;
} {
  const meta = {
    success: {
      title: 'Đang kiểm tra thanh toán',
      subtitle:
        'Vui lòng quay lại ứng dụng Lambe để kiểm tra kết quả chính thức.',
      accent: '#059669',
      bg: '#ECFDF5',
      border: '#A7F3D0',
      badge: 'CHỜ XÁC NHẬN',
      symbol: '&#10003;',
    },
    error: {
      title: 'Thanh toán không thành công',
      subtitle:
        'Giao dịch gặp sự cố trong quá trình xử lý. Vui lòng quay lại ứng dụng Lambe để thử lại.',
      accent: '#BA1A1A',
      bg: '#FEF2F2',
      border: '#FECACA',
      badge: 'THẤT BẠI',
      symbol: '&#10005;',
    },
    cancel: {
      title: 'Bạn đã hủy thanh toán',
      subtitle:
        'Yêu cầu nạp tiền chưa được hoàn tất. Bạn có thể đóng trang này và tạo giao dịch mới trong ứng dụng Lambe.',
      accent: '#D97706',
      bg: '#FFFBEB',
      border: '#FDE68A',
      badge: 'ĐÃ HỦY',
      symbol: '!',
    },
  }[result];

  const safeRef = topUpId
    ? `<div class="ref"><span>Mã tham chiếu</span><strong>${escapeHtml(topUpId)}</strong></div>`
    : '';

  return {
    contentSecurityPolicy:
      "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'",
    html: `<!doctype html><html lang="vi"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${meta.title} - Lambe</title><style>*{box-sizing:border-box}body{font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;background:#F8F9FF;color:#0B1C30;margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px}.card{width:100%;max-width:420px;background:#fff;border-radius:24px;padding:32px 24px;text-align:center;box-shadow:0 12px 32px rgba(11,28,48,.08);border:1px solid #E5EEFF}.icon{width:72px;height:72px;border-radius:50%;margin:0 auto 18px;display:flex;align-items:center;justify-content:center;font-size:32px;font-weight:700;color:${meta.accent};background:${meta.bg};border:2px solid ${meta.border}}.badge{display:inline-block;padding:4px 12px;border-radius:999px;font-size:11px;font-weight:700;letter-spacing:.6px;color:${meta.accent};background:${meta.bg};margin-bottom:12px}h1{font-size:20px;line-height:1.3;margin:0 0 10px;color:#0B1C30}p{font-size:14px;line-height:1.55;color:#475569;margin:0 0 20px}.ref{background:#F8FAFC;border:1px solid #E2E8F0;border-radius:14px;padding:12px 14px;margin-bottom:20px;display:flex;flex-direction:column;gap:4px}.ref span{font-size:11px;color:#64748B;text-transform:uppercase;letter-spacing:.5px}.ref strong{font-size:13px;color:#0B1C30;word-break:break-all}.hint{font-size:13px;font-weight:600;color:#005C55;background:#F0FDFA;border:1px solid #CCFBF1;border-radius:14px;padding:12px 16px}</style></head><body><main class="card"><div class="icon">${meta.symbol}</div><div class="badge">${meta.badge}</div><h1>${meta.title}</h1><p>${meta.subtitle}</p>${safeRef}<div class="hint">Đóng trình duyệt này để quay lại ứng dụng Lambe</div></main></body></html>`,
  };
}

function escapeHtml(value: string): string {
  return value.replace(
    /[&<>"']/g,
    (character) =>
      ({
        '&': '&amp;',
        '<': '&lt;',
        '>': '&gt;',
        '"': '&quot;',
        "'": '&#39;',
      })[character] ?? character,
  );
}
