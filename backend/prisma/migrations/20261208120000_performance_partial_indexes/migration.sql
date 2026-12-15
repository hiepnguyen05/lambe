-- Partial indexes for high-frequency polling workers, booking lock hot path, and maintenance crons.

CREATE INDEX IF NOT EXISTS "provider_op_notif_unsequenced_idx"
  ON "provider_operational_notifications" ("createdAt", "id")
  WHERE "streamSequence" IS NULL;

CREATE INDEX IF NOT EXISTS "service_orders_provider_pending_deadline_idx"
  ON "service_orders" ("providerId", "providerResponseDeadlineAt", "id")
  WHERE "status" = 'PENDING_PROVIDER';

CREATE INDEX IF NOT EXISTS "provider_avail_sessions_open_heartbeat_idx"
  ON "provider_availability_sessions" ("lastHeartbeatAt")
  WHERE "endedAt" IS NULL;

CREATE INDEX IF NOT EXISTS "push_outbox_cleanup_idx"
  ON "push_outbox" ("createdAt")
  WHERE "sentAt" IS NOT NULL OR "failedAt" IS NOT NULL;
