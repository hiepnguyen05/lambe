import { HttpException, HttpStatus } from '@nestjs/common';
import type { Response } from 'express';

const MAX_NOTIFICATION_STREAMS_PER_USER = 5;
const STREAM_LIFETIME_MS = 30_000;
// shortcut: per-user cap is in-process memory; move activeStreams to Redis INCR/DECR with TTL when horizontally scaling SSE replicas.
const activeStreams = new Map<string, number>();

// Subscribe first, then replay from PostgreSQL; Redis is only a wakeup signal.
export async function streamNotifications<T extends { id: string }>(
  response: Response,
  initialAfter: string | undefined,
  read: (after?: string) => Promise<T[]>,
  subscribe: (refresh: () => void) => Promise<() => Promise<void>>,
  userId?: string,
  authExpiresAt?: number,
): Promise<void> {
  let trackedUserId: string | undefined;
  if (userId) {
    const current = activeStreams.get(userId) ?? 0;
    if (current >= MAX_NOTIFICATION_STREAMS_PER_USER) {
      throw new HttpException(
        'Quá nhiều kết nối thông báo đồng thời.',
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
    activeStreams.set(userId, current + 1);
    trackedUserId = userId;
  }

  let after = initialAfter,
    refreshing = false,
    pending = false,
    ready = false;
  const write = (rows: T[]) => {
    for (const row of rows) {
      after = row.id;
      response.write(
        `id: ${row.id}\nevent: notification\ndata: ${JSON.stringify(row)}\n\n`,
      );
    }
  };
  const refresh = async () => {
    if (response.destroyed || response.writableEnded) return;
    if (!ready || refreshing) {
      pending = true;
      return;
    }
    refreshing = true;
    try {
      do {
        pending = false;
        const rows = await read(after);
        if (response.destroyed || response.writableEnded) return;
        write(rows);
        if (rows.length === 50) pending = true;
      } while (pending);
    } catch {
      response.end();
    } finally {
      refreshing = false;
    }
  };
  let unsubscribe: () => Promise<void> = () => Promise.resolve();
  let subscribed = false;
  let closed = response.destroyed || response.writableEnded;
  let released = false;
  const releaseSlot = () => {
    if (released || !trackedUserId) return;
    released = true;
    const next = (activeStreams.get(trackedUserId) ?? 1) - 1;
    if (next <= 0) activeStreams.delete(trackedUserId);
    else activeStreams.set(trackedUserId, next);
  };
  const timers: {
    poll?: ReturnType<typeof setInterval>;
    keepalive?: ReturnType<typeof setInterval>;
    timeout?: ReturnType<typeof setTimeout>;
  } = {};
  const stopSubscription = async () => {
    const stop = unsubscribe;
    unsubscribe = () => Promise.resolve();
    await stop();
  };
  const cleanup = () => {
    closed = true;
    releaseSlot();
    clearInterval(timers.poll);
    clearInterval(timers.keepalive);
    clearTimeout(timers.timeout);
    void stopSubscription().catch(() => undefined);
  };
  // A client can disconnect while subscription setup or the initial database read is pending.
  response.once('close', cleanup);
  try {
    unsubscribe = await subscribe(() => void refresh());
    subscribed = true;
  } catch {
    /* PostgreSQL polling remains available as fallback. */
  }
  if (closed) {
    releaseSlot();
    await stopSubscription();
    response.off('close', cleanup);
    return;
  }
  let initial: T[];
  try {
    initial = await read(after);
  } catch (error) {
    releaseSlot();
    await stopSubscription();
    response.off('close', cleanup);
    throw error;
  }
  if (closed) return;
  openEventStream(response);
  ready = true;
  write(initial);
  if (pending || initial.length === 50) void refresh();
  if (closed) return;
  if (!subscribed) {
    timers.poll = setInterval(() => void refresh(), 10_000);
  }
  timers.keepalive = setInterval(() => {
    if (!response.destroyed && !response.writableEnded) {
      response.write(': ping\n\n');
    }
  }, 15_000);
  const lifetime =
    authExpiresAt === undefined
      ? STREAM_LIFETIME_MS
      : Math.max(0, Math.min(120_000, authExpiresAt - Date.now()));
  timers.timeout = setTimeout(() => response.end(), lifetime);
}

export function openEventStream(response: Response): void {
  response.setHeader('Content-Type', 'text/event-stream; charset=utf-8');
  response.setHeader('Cache-Control', 'no-cache, no-transform');
  response.setHeader('X-Accel-Buffering', 'no');
  response.flushHeaders();
}
