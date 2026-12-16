import {
  Activity,
  Award,
  BadgeCheck,
  Bath,
  Bell,
  Briefcase,
  Brush,
  BrushCleaning,
  Building2,
  Calendar,
  Camera,
  CheckCircle2,
  Clock,
  Coffee,
  Crown,
  Droplet,
  Droplets,
  Eye,
  Feather,
  Flame,
  Flower,
  Flower2,
  Footprints,
  Gem,
  Gift,
  Glasses,
  Hand,
  Heart,
  HeartPulse,
  Home,
  Image,
  LayoutGrid,
  Leaf,
  MapPin,
  Medal,
  MessageCircle,
  Moon,
  Paintbrush,
  Palette,
  Percent,
  Phone,
  Pill,
  Pipette,
  Scissors,
  Shield,
  ShieldCheck,
  Shirt,
  ShoppingBag,
  Smile,
  Sparkles,
  SprayCan,
  Star,
  Stethoscope,
  Store,
  Sun,
  Syringe,
  Tag,
  Thermometer,
  Ticket,
  Timer,
  Toothbrush,
  ToothbrushSparkles,
  Trees,
  Trophy,
  User,
  UserCheck,
  Users,
  Wand2,
  WandSparkles,
  Waves,
  Wind,
  Zap,
  type LucideIcon,
} from 'lucide-react';

// Curated static beauty/spa/salon/UI registry: avoids importing lucide-react/dynamicIconImports.mjs
// which previously emitted 1,840+ individual chunk files and a 149 KB icon map.
const CURATED_LUCIDE_ICONS = {
  activity: Activity,
  award: Award,
  'badge-check': BadgeCheck,
  bath: Bath,
  bell: Bell,
  briefcase: Briefcase,
  brush: Brush,
  'brush-cleaning': BrushCleaning,
  'building-2': Building2,
  calendar: Calendar,
  camera: Camera,
  'check-circle-2': CheckCircle2,
  clock: Clock,
  coffee: Coffee,
  crown: Crown,
  droplet: Droplet,
  droplets: Droplets,
  eye: Eye,
  feather: Feather,
  flame: Flame,
  flower: Flower,
  'flower-2': Flower2,
  footprints: Footprints,
  gem: Gem,
  gift: Gift,
  glasses: Glasses,
  hand: Hand,
  heart: Heart,
  'heart-pulse': HeartPulse,
  home: Home,
  image: Image,
  'layout-grid': LayoutGrid,
  leaf: Leaf,
  'map-pin': MapPin,
  medal: Medal,
  'message-circle': MessageCircle,
  moon: Moon,
  paintbrush: Paintbrush,
  palette: Palette,
  percent: Percent,
  phone: Phone,
  pill: Pill,
  pipette: Pipette,
  scissors: Scissors,
  shield: Shield,
  'shield-check': ShieldCheck,
  shirt: Shirt,
  'shopping-bag': ShoppingBag,
  smile: Smile,
  sparkles: Sparkles,
  'spray-can': SprayCan,
  star: Star,
  stethoscope: Stethoscope,
  store: Store,
  sun: Sun,
  syringe: Syringe,
  tag: Tag,
  thermometer: Thermometer,
  ticket: Ticket,
  timer: Timer,
  toothbrush: Toothbrush,
  'toothbrush-sparkles': ToothbrushSparkles,
  trees: Trees,
  trophy: Trophy,
  user: User,
  'user-check': UserCheck,
  users: Users,
  'wand-2': Wand2,
  'wand-sparkles': WandSparkles,
  waves: Waves,
  wind: Wind,
  zap: Zap,
} satisfies Record<string, LucideIcon>;

export type LucideIconName = keyof typeof CURATED_LUCIDE_ICONS;

const LUCIDE_ICON_URL_PATTERN =
  /^https?:\/\/(?:www\.)?lucide\.dev\/icons\/([a-zA-Z0-9_-]+)(?:[/?#].*)?$/i;

const ALL_LUCIDE_ICON_NAMES = Object.keys(
  CURATED_LUCIDE_ICONS,
) as LucideIconName[];

export function extractLucideIconSlug(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed) return '';
  const urlMatch = trimmed.match(LUCIDE_ICON_URL_PATTERN);
  if (urlMatch?.[1]) {
    return urlMatch[1];
  }
  return trimmed;
}

export function isLucideIconUrl(raw: string): boolean {
  return LUCIDE_ICON_URL_PATTERN.test(raw.trim());
}

export function toKebabCaseIconName(raw: string): string {
  const slug = extractLucideIconSlug(raw);
  if (!slug) return '';
  return slug
    .replace(/([a-z0-9])([A-Z])/g, '$1-$2')
    .replace(/([a-zA-Z])([0-9])/g, '$1-$2')
    .toLowerCase()
    .replace(/[_\s]+/g, '-')
    .replace(/-+/g, '-')
    .replace(/^-|-$/g, '');
}

export function resolveLucideIconName(
  raw?: string | null,
): LucideIconName | null {
  if (!raw) return null;
  const slug = extractLucideIconSlug(raw);
  if (!slug) return null;

  const directKebab = slug
    .toLowerCase()
    .replace(/[_\s]+/g, '-')
    .replace(/-+/g, '-')
    .replace(/^-|-$/g, '');
  if (directKebab && Object.hasOwn(CURATED_LUCIDE_ICONS, directKebab)) {
    return directKebab as LucideIconName;
  }

  const camelKebab = toKebabCaseIconName(slug);
  if (camelKebab && Object.hasOwn(CURATED_LUCIDE_ICONS, camelKebab)) {
    return camelKebab as LucideIconName;
  }

  return null;
}

export function searchLucideIcons(
  query: string,
  limit = 24,
  excludeNames?: ReadonlySet<string>,
): LucideIconName[] {
  const normalized = toKebabCaseIconName(query);
  if (!normalized) return [];

  const tokens = normalized.split('-').filter(Boolean);
  if (tokens.length === 0) return [];

  const exact: LucideIconName[] = [];
  const startsWith: LucideIconName[] = [];
  const includes: LucideIconName[] = [];
  const allTokens: LucideIconName[] = [];

  for (const name of ALL_LUCIDE_ICON_NAMES) {
    if (excludeNames?.has(name)) continue;

    if (name === normalized) {
      exact.push(name);
    } else if (name.startsWith(normalized)) {
      startsWith.push(name);
    } else if (name.includes(normalized)) {
      includes.push(name);
    } else if (tokens.length > 1 && tokens.every((t) => name.includes(t))) {
      allTokens.push(name);
    }
  }

  return [...exact, ...startsWith, ...includes, ...allTokens].slice(0, limit);
}

export function getCachedLucideIcon(
  name: LucideIconName,
): LucideIcon | undefined {
  return CURATED_LUCIDE_ICONS[name];
}

export function loadLucideIcon(
  name: LucideIconName,
): Promise<LucideIcon | null> {
  return Promise.resolve(CURATED_LUCIDE_ICONS[name] ?? null);
}
