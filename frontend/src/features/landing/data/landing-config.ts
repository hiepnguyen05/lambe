import { isSafeHttpUrl } from '../../../lib/safe-url';

const env = import.meta.env ?? {};

function readSafeUrl(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  return isSafeHttpUrl(trimmed) ? trimmed : null;
}

function readText(raw: unknown, fallback: string): string {
  if (typeof raw !== 'string') return fallback;
  const trimmed = raw.trim();
  return trimmed || fallback;
}

export const LANDING_CONFIG = {
  brandName: 'Lambe',
  tagline: 'Làm đẹp chuẩn chuyên gia — ngay tại không gian của bạn',
  androidDownloadUrl: readSafeUrl(env.VITE_APP_ANDROID_URL),
  iosDownloadUrl: readSafeUrl(env.VITE_APP_IOS_URL),
  supportEmail: readText(env.VITE_SUPPORT_EMAIL, 'hotro@lambe.vn'),
  supportHotline: readText(env.VITE_SUPPORT_HOTLINE, '1900 6868'),
  serviceArea: readText(env.VITE_SERVICE_AREA, 'TP. Hồ Chí Minh & Hà Nội'),
} as const;
