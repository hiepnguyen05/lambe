const API_BASE_URL = (import.meta.env?.VITE_API_URL || '/api').replace(/\/$/, '');

export class PublicApiError extends Error {
  readonly status: number;

  constructor(message: string, status: number) {
    super(message);
    this.name = 'PublicApiError';
    this.status = status;
  }
}

interface PublicRequestOptions {
  signal?: AbortSignal;
  timeoutMs?: number;
}

export async function publicApiGet<T>(
  path: string,
  options: PublicRequestOptions = {},
): Promise<T> {
  const { signal, timeoutMs = 6000 } = options;
  const controller = new AbortController();

  const onExternalAbort = () => controller.abort();
  if (signal) {
    if (signal.aborted) {
      controller.abort();
    } else {
      signal.addEventListener('abort', onExternalAbort, { once: true });
    }
  }

  const timer = globalThis.setTimeout(() => controller.abort(), timeoutMs);

  try {
    const response = await fetch(`${API_BASE_URL}${path}`, {
      method: 'GET',
      headers: { Accept: 'application/json' },
      signal: controller.signal,
    });

    const text = await response.text();
    let parsed: unknown = null;
    if (text) {
      try {
        parsed = JSON.parse(text);
      } catch {
        throw new PublicApiError('Máy chủ trả về dữ liệu không hợp lệ.', response.status);
      }
    }

    if (!response.ok) {
      throw new PublicApiError('Không thể tải dữ liệu công khai.', response.status);
    }

    return parsed as T;
  } catch (error) {
    if (error instanceof PublicApiError) {
      throw error;
    }
    throw new PublicApiError('Không thể kết nối đến máy chủ Lambe.', 0);
  } finally {
    globalThis.clearTimeout(timer);
    if (signal) {
      signal.removeEventListener('abort', onExternalAbort);
    }
  }
}
