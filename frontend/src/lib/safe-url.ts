export function isSafeHttpUrl(raw?: string | null): boolean {
  if (!raw) return false;
  try {
    const parsed = new URL(raw);
    return parsed.protocol === 'https:' || parsed.protocol === 'http:';
  } catch {
    return false;
  }
}

export function openSafeExternalUrl(raw?: string | null): boolean {
  if (!isSafeHttpUrl(raw)) return false;
  window.open(raw!, '_blank', 'noopener,noreferrer');
  return true;
}
