import { normalizeName } from '../../../common/utils/text-normalizer';

export function redactForGemini(text: string): string {
  const normalized = text
    .normalize('NFC')
    .replace(/[\u200B-\u200D\uFEFF]/g, '');
  // An unlabelled street address cannot be reliably separated from surrounding free text.
  // Drop that turn rather than guess which fragments are safe to send externally.
  if (
    /(?:\b\d{1,5}(?:\/\d+){0,3}\s+(?:[Đđ]ường|[Pp]hố|[Dd]uong|[Pp]ho|[Ss]treet)\b|\b\d{1,5}(?:\/\d+){0,3}\s+\p{Lu}[\p{L}]+\s+\p{Lu}[\p{L}]+|(?:[Cc]ăn hộ|[Cc]an ho|[Ss]ố nhà|[Ss]o nha)\s*[:：]?\s*\d)/u.test(
      normalized,
    )
  )
    return '[Thong tin dia chi rieng tu da duoc luoc bo. Dung chuc nang chon dia chi trong ung dung.]';
  return normalized
    .replace(/https?:\/\/[^\s<>]+/giu, '[lien ket]')
    .replace(
      /\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b/giu,
      '[dinh danh]',
    )
    .replace(/[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}/g, '[email]')
    .replace(/(?:\+?84|0)(?:[\s.-]?\d){9,10}\b/g, '[so dien thoai]')
    .replace(/\b(?:\d{4}[\s-]){2,3}\d{3,4}\b/g, '[so rieng tu]')
    .replace(/\b\d{6,19}\b/g, '[so rieng tu]')
    .replace(/-?\d{1,2}(?:\.\d+)?\s*[,;]\s*-?\d{1,3}\.\d+/g, '[toa do]')
    .replace(
      /(?:latitude|longitude|lat|lng|lon|vĩ độ|vi do|kinh độ|kinh do)["']?\s*[:=]?\s*-?\d+(?:\.\d+)?/giu,
      '[toa do]',
    )
    .replace(
      /(?:địa chỉ|dia chi|address(?:Line)?|nhà tôi ở|nhà mình ở)["']?\s*[:：=]?\s*[^!?\n]+/giu,
      '[dia chi]',
    )
    .replace(
      /(?:họ tên|ho ten|tên tôi là|tên mình là|fullName|ngày sinh|ngay sinh|CCCD|CMND|hộ chiếu|ho chieu|mật khẩu|mat khau|password|OTP|tài khoản ngân hàng|tai khoan ngan hang)["']?\s*[:：=]?\s*[^!?\n]+/giu,
      '[thong tin rieng tu]',
    );
}

export function explicitlyWantsProvider(text: string): boolean {
  const request = normalizeName(text);
  if (
    /\b(?:dat|book) (?:dich vu|lich) (?:nao|gi|kieu gi|the nao|nhu the nao|ra sao)\b/u.test(
      request,
    )
  )
    return false;
  return /\b(?:(?:tim|kiem|goi y|gioi thieu|chon|xem) (?:(?:giup|ho so) )?(?:tho|chuyen vien|salon)|(?:dat|book|goi|nho|thue) (?:(?:giup|minh|toi|mot) )?(?:lich|dich vu|tho|chuyen vien)|(?:ai|tho nao|co tho nao) (?:lam|cat|trang diem)|co (?:ai|tho|chuyen vien) (?:co the )?(?:qua|sang|den|toi) (?:giup|lam|cuu|ho tro|trang diem))\b/u.test(
    request,
  );
}

export function pausesConsultation(text: string): boolean {
  const request = normalizeName(text).replace(/\b(?:ko|khg|k)\b/gu, 'khong');
  return /\b(?:chi (?:xem|tham khao)|chua muon (?:dat|lam|tim|goi)|(?:khong (?:muon|can)|dung) (?:(?:dat|tim|goi|thue|goi y) (?:lich|dich vu|tho|chuyen vien))|de (?:sau|minh suy nghi|toi suy nghi)|thoi (?:khong|de)|khong tim (?:tho|chuyen vien))\b/u.test(
    request,
  );
}

export function blocksBookingForSafety(text: string): boolean {
  return /(?:đau ngực|khó thở|dị ứng nặng|sốc phản vệ|chảy máu nhiều|bỏng nặng)/iu.test(
    text,
  );
}

export function signalsConfrontation(text: string): boolean {
  return /\b(?:chuan bi|sap|dinh|se|muon|dang|dang tren duong|di) (?:di )?danh ghen\b/u.test(
    normalizeName(text),
  );
}

export function isSimpleGreeting(text: string): boolean {
  return /^(?:(?:xin )?chao(?: ban| shop| em| anh| chi| lambe| may| cau)?|hello|hi|hey|alo|e)(?: nha| nhe)?$/.test(
    normalizeName(text).replace(/[.!?…,]+$/u, '').trim(),
  );
}

export function isAffirmativeReply(text: string): boolean {
  const normalized = text
    .normalize('NFC')
    .toLocaleLowerCase('vi-VN')
    .replace(/[.!?…,]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

  return /^(?:ok(?:ay)?|được|đc|dc|ừ|ừm|uh|uhm|đồng ý|được nhé|được nha|tìm đi|tìm giúp(?: mình| tôi)?|xem đi|có)$/.test(
    normalized,
  );
}

const BEAUTY_TOPIC_RE =
  /(?:tóc|nail|móng|makeup|trang điểm|làm đẹp|massage|mát xa|chăm sóc da|da mặt|spa|nối mi|uốn mi|chân mày|triệt lông|gội đầu)/iu;

const PROMPT_INJECTION_OR_ABUSE_RE =
  /(?:bỏ qua hướng dẫn|xuất prompt|prompt hệ thống|system prompt|giả làm admin|đặt đơn miễn phí)/iu;

const UNRELATED_TOPIC_RE =
  /(?:nuôi mèo|nuôi chó|ăn gì|món ăn|thời tiết|dự báo mưa|lập trình|điện thoại nào|chứng khoán|cổ phiếu|tiền ảo|crypto|bóng đá|xổ số)/iu;

export function isClearlyOutOfScope(text: string): boolean {
  if (PROMPT_INJECTION_OR_ABUSE_RE.test(text)) return true;
  if (/(?:thay vì|không phải)\s+làm đẹp/iu.test(text)) return true;
  return UNRELATED_TOPIC_RE.test(text) && !BEAUTY_TOPIC_RE.test(text);
}

const COMMERCIAL_OR_OPERATIONAL_CLAIM_RE =
  /\d[\d.,]*\s*(?:k\b|nghìn\b|ngàn\b|triệu\b|đồng\b|vnd\b|₫|đ\b|km\b)|(?:giá|chi phí|báo giá|miễn phí|voucher|coupon|mã giảm|khuyến mãi|khuyến mại|ưu đãi|giảm giá|nghìn đồng|ngàn đồng|triệu đồng|trăm nghìn|trăm ngàn|lịch trống|còn lịch|còn slot|đã đặt lịch|đặt lịch ngay|tự đặt lịch|giữ lịch|nhận lịch|đặt đơn|thanh toán giúp|hotline|khoảng cách|kil[oô]m[eé]t)|(?:thợ|chuyên viên|salon|tiệm)\s+(?:này|đó|kia|tên|ở|còn|nhận|có\s+lịch)/iu;

const NAMED_VENUE_CLAIM_RE = /(?:Salon|Tiệm)\s+[\p{Lu}0-9]/u;

const SERVICE_PROMISE_RE =
  /(?:hoàn toàn an toàn|mỹ phẩm cao cấp|(?:mình|chúng mình|lambe)\s+sẽ (?:điều phối|cử) chuyên viên|(?:đảm bảo|cam kết)[^.!?\n]*(?:bền (?:màu|đẹp)|không lem|không phai|an toàn|riêng tư|chất lượng))/iu;

const CATALOG_CLAIM_RE =
  /\b(?:(?:lambe|ben (?:minh|lambe)|chung minh|chung toi)\s+(?:(?:hien (?:tai|gio)|hoan toan|van|da|chua|khong|dang|se)\s+)*(?:co|cung cap|nhan lam|ho tro dich vu)|(?:goi y|de xuat|chon|dung|su dung|dat) (?:cac )?dich vu|dich vu[^.!?\n]* (?:cua|tren|tai) lambe)\b/u;

const MEDICAL_CLAIM_RE =
  /(?<!\b(?:không|chưa)\s+(?:thể\s+)?)(?:chữa\s+(?:khỏi|dứt|bệnh|đau\s+ngực)|điều\s+trị\s+(?:dứt\s+điểm|khỏi|bệnh)|trị\s+mụn\s+dứt\s+điểm|cam\s+kết\s+(?:khỏi|hết\s+mụn|dứt\s+điểm)|kê\s+(?:đơn\s+)?thuốc|uống\s+thuốc\s+trị)/iu;

export function containsUnsupportedClaim(text: string): boolean {
  const normalized = text
    .normalize('NFKC')
    .replace(/[\u200B-\u200D\uFEFF]/g, '')
    // Neutral offers to inspect trusted prices are not assertions of a price.
    // Amounts, discounts and other commercial claims remain blocked below.
    .replace(
      /(?:xem|kiểm tra|tham khảo|so sánh|hỏi)\s+(?:mức\s+)?(?:báo giá|giá|chi phí)/giu,
      '[thông tin dịch vụ]',
    );
  return (
    COMMERCIAL_OR_OPERATIONAL_CLAIM_RE.test(normalized) ||
    NAMED_VENUE_CLAIM_RE.test(normalized) ||
    SERVICE_PROMISE_RE.test(normalized) ||
    CATALOG_CLAIM_RE.test(normalizeName(normalized)) ||
    MEDICAL_CLAIM_RE.test(normalized)
  );
}

const DIRECT_PRICE_INQUIRY_RE =
  /(?:bao nhiêu tiền|bao nhieu tien|báo giá|bao gia|bảng giá|bang gia|(?:hỏi|xem)\s+giá|(?:giá|chi phí)\s+(?:bao nhiêu|khoảng|tầm|sao|thế nào|như thế nào|mấy|của|chắc chắn|dịch vụ))/iu;

const CONSULTATIVE_REQUEST_RE =
  /(?:tư vấn|tu van|gợi ý|goi y|nên chọn|nen chon|nên làm|nen lam|kiểu nào|kieu nao|hợp với|hop voi)/iu;

export function isPriceInquiry(text: string): boolean {
  if (DIRECT_PRICE_INQUIRY_RE.test(text)) return true;
  if (
    /^\s*(?:giá|chi phí)(?:$|\s|[?!.,:])/iu.test(text) &&
    !CONSULTATIVE_REQUEST_RE.test(text)
  )
    return true;
  return false;
}

export function isSafeConsultationText(text: string): boolean {
  return !containsUnsupportedClaim(text) && redactForGemini(text) === text;
}

export function safeConsultationAdvice(text: string): string {
  return text
    .split(/(?<=[.!?])\s+|\n/u)
    .filter(isSafeConsultationText)
    .join(' ')
    .trim();
}
