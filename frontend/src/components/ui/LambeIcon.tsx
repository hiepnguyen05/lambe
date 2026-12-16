import { createElement, useEffect, useState } from 'react';
import {
  Scissors,
  Flame,
  Palette,
  Brush,
  Paintbrush,
  Flower2,
  Smile,
  Sparkles,
  Droplets,
  Bath,
  Wand2,
  Eye,
  Heart,
  ShieldCheck,
  CheckCircle2,
  Clock,
  Calendar,
  Star,
  LayoutGrid,
  type LucideIcon,
} from 'lucide-react';
import {
  getCachedLucideIcon,
  isLucideIconUrl,
  loadLucideIcon,
  resolveLucideIconName,
  type LucideIconName,
} from '../../lib/lucide-icons';

const STATIC_LUCIDE_MAP: Record<string, LucideIcon> = {
  scissors: Scissors,
  flame: Flame,
  palette: Palette,
  brush: Brush,
  paintbrush: Paintbrush,
  'flower-2': Flower2,
  smile: Smile,
  sparkles: Sparkles,
  droplets: Droplets,
  bath: Bath,
  'wand-2': Wand2,
  eye: Eye,
  heart: Heart,
  'shield-check': ShieldCheck,
  'check-circle-2': CheckCircle2,
  clock: Clock,
  calendar: Calendar,
  star: Star,
  'layout-grid': LayoutGrid,
};

const LEGACY_ALIAS_MAP: Record<string, LucideIcon> = {
  // Nhóm tóc, cắt tỉa & salon
  content_cut: Scissors,
  cut: Scissors,
  hair: Scissors,

  // Nhóm nhiệt, uốn tóc, sấy
  heat: Flame,
  fire: Flame,
  air: Flame,
  airwave: Flame,

  // Nhóm nhuộm tóc & bảng màu
  color: Palette,

  // Nhóm làm móng & cọ vẽ
  nail: Brush,

  // Nhóm spa, hoa & thư giãn
  spa: Flower2,
  self_improvement: Flower2,
  local_florist: Flower2,

  // Nhóm chăm sóc da & khuôn mặt
  face: Smile,
  face_3: Smile,
  face_4: Smile,
  face_6: Smile,

  // Nhóm trang điểm, combo & làm đẹp
  face_retouching_natural: Sparkles,
  auto_awesome: Sparkles,
  health_and_beauty: Sparkles,
  cheer: Sparkles,

  // Nhóm gội đầu, nước & vệ sinh
  wash: Droplets,
  water_drop: Droplets,
  shower: Bath,

  // Nhóm tẩy tóc & nâng tone
  cleaning_services: Wand2,

  // Nhóm mắt, nối mi
  visibility: Eye,

  // Nhóm môi, phun xăm thẩm mỹ
  lips: Heart,
  lip: Heart,

  // Nhóm an toàn & chứng nhận
  verified: CheckCircle2,
  check_circle: CheckCircle2,

  // Đồng hồ & Lịch
  schedule: Clock,
  category: LayoutGrid,
};

type ResolvedIcon =
  | { kind: 'static'; Component: LucideIcon }
  | { kind: 'dynamic'; name: LucideIconName };

function resolveIconCode(raw?: string | null): ResolvedIcon {
  if (!raw || !raw.trim()) {
    return { kind: 'static', Component: Sparkles };
  }

  const trimmed = raw.trim();
  const kebabKey = trimmed
    .toLowerCase()
    .replace(/[_\s]+/g, '-')
    .replace(/-+/g, '-');

  const staticHit = STATIC_LUCIDE_MAP[kebabKey];
  if (staticHit) {
    return { kind: 'static', Component: staticHit };
  }

  const dynamicName = resolveLucideIconName(trimmed);
  if (dynamicName) {
    const staticByResolved = STATIC_LUCIDE_MAP[dynamicName];
    if (staticByResolved) {
      return { kind: 'static', Component: staticByResolved };
    }
    return { kind: 'dynamic', name: dynamicName };
  }

  const snakeKey = kebabKey.replace(/-/g, '_');
  const legacyHit = LEGACY_ALIAS_MAP[snakeKey];
  if (legacyHit) {
    return { kind: 'static', Component: legacyHit };
  }

  return { kind: 'static', Component: Sparkles };
}

function DynamicLucideIcon({
  name,
  className,
  size,
}: {
  name: LucideIconName;
  className: string;
  size?: number;
}) {
  const [loaded, setLoaded] = useState<{
    name: LucideIconName;
    Component: LucideIcon;
  } | null>(null);

  const cached = getCachedLucideIcon(name);
  const IconComponent =
    cached ?? (loaded?.name === name ? loaded.Component : undefined);

  useEffect(() => {
    if (cached) return;
    let cancelled = false;
    void loadLucideIcon(name).then((Component) => {
      if (!cancelled && Component) {
        setLoaded({ name, Component });
      }
    });
    return () => {
      cancelled = true;
    };
  }, [name, cached]);

  if (!IconComponent) {
    return <Sparkles className={`${className} opacity-40`} size={size} />;
  }

  return createElement(IconComponent, { className, size });
}

function renderResolvedIcon(
  resolved: ResolvedIcon,
  className: string,
  size?: number,
) {
  if (resolved.kind === 'dynamic') {
    return (
      <DynamicLucideIcon
        name={resolved.name}
        className={className}
        size={size}
      />
    );
  }
  const IconComponent = resolved.Component;
  return createElement(IconComponent, { className, size });
}

export interface LambeIconProps {
  nameOrUrl?: string | null;
  className?: string;
  imgClassName?: string;
  size?: number;
  fallbackName?: string;
}

export function LambeIcon({
  nameOrUrl,
  className = 'w-5 h-5',
  imgClassName,
  size,
  fallbackName,
}: LambeIconProps) {
  const [failedUrl, setFailedUrl] = useState<string | null>(null);

  if (!nameOrUrl) {
    return <Sparkles className={className} size={size} />;
  }

  const trimmed = nameOrUrl.trim();

  // 1. Nếu là URL ảnh hoặc vector SVG từ CDN / Cloudinary (trừ trang tra cứu lucide.dev/icons/...)
  if (
    (trimmed.startsWith('http://') || trimmed.startsWith('https://')) &&
    !isLucideIconUrl(trimmed)
  ) {
    let cleanUrl = trimmed;
    let fallback = fallbackName;
    const hashIndex = trimmed.indexOf('#');
    if (hashIndex !== -1) {
      cleanUrl = trimmed.substring(0, hashIndex);
      const hash = trimmed.substring(hashIndex + 1);
      const match = hash.match(/fallback=([a-zA-Z0-9_-]+)/);
      if (match) {
        fallback = match[1];
      }
    }

    if (failedUrl !== cleanUrl) {
      return (
        <img
          src={cleanUrl}
          alt="icon"
          loading="lazy"
          decoding="async"
          className={imgClassName || 'w-full h-full object-cover block'}
          style={size && !imgClassName ? { width: size, height: size } : undefined}
          onError={() => setFailedUrl(cleanUrl)}
        />
      );
    }

    // Khi ảnh bị lỗi, hiển thị mã icon dự phòng
    return renderResolvedIcon(
      resolveIconCode(fallback || 'sparkles'),
      className,
      size,
    );
  }

  // 2. Nếu là mã Icon chuẩn Lucide / Legacy
  return renderResolvedIcon(resolveIconCode(trimmed), className, size);
}
