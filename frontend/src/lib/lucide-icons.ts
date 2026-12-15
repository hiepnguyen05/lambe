import type { LucideIcon } from 'lucide-react';
import dynamicIconImports from 'lucide-react/dynamicIconImports.mjs';

export type LucideIconName = keyof typeof dynamicIconImports;

const LUCIDE_ICON_URL_PATTERN =
  /^https?:\/\/(?:www\.)?lucide\.dev\/icons\/([a-zA-Z0-9_-]+)(?:[/?#].*)?$/i;

const ALL_LUCIDE_ICON_NAMES = Object.keys(
  dynamicIconImports,
) as LucideIconName[];

const loadedIconCache = new Map<LucideIconName, LucideIcon>();
const pendingIconLoads = new Map<LucideIconName, Promise<LucideIcon | null>>();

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
  if (directKebab && Object.hasOwn(dynamicIconImports, directKebab)) {
    return directKebab as LucideIconName;
  }

  const camelKebab = toKebabCaseIconName(slug);
  if (camelKebab && Object.hasOwn(dynamicIconImports, camelKebab)) {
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
  return loadedIconCache.get(name);
}

export function loadLucideIcon(
  name: LucideIconName,
): Promise<LucideIcon | null> {
  const cached = loadedIconCache.get(name);
  if (cached) {
    return Promise.resolve(cached);
  }

  const pending = pendingIconLoads.get(name);
  if (pending) {
    return pending;
  }

  const importer = dynamicIconImports[name];
  if (!importer) {
    return Promise.resolve(null);
  }

  const promise = importer()
    .then((mod) => {
      const component = mod.default;
      if (component) {
        loadedIconCache.set(name, component);
        return component;
      }
      return null;
    })
    .catch(() => null)
    .finally(() => {
      pendingIconLoads.delete(name);
    });

  pendingIconLoads.set(name, promise);
  return promise;
}
