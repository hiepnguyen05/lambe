-- Performance indexes for hot order queries, service review joins, admin analytics, and pending push outbox polling.

CREATE INDEX IF NOT EXISTS "users_createdAt_idx"
  ON "users" ("createdAt");

CREATE INDEX IF NOT EXISTS "provider_profiles_createdAt_idx"
  ON "provider_profiles" ("createdAt");

CREATE INDEX IF NOT EXISTS "service_orders_customerId_status_createdAt_id_idx"
  ON "service_orders" ("customerId", "status", "createdAt" DESC, "id" DESC);

CREATE INDEX IF NOT EXISTS "service_orders_providerId_createdAt_id_idx"
  ON "service_orders" ("providerId", "createdAt" DESC, "id" DESC);

CREATE INDEX IF NOT EXISTS "service_orders_providerId_status_expectedStartAt_id_idx"
  ON "service_orders" ("providerId", "status", "expectedStartAt", "id");

CREATE INDEX IF NOT EXISTS "service_orders_providerServiceId_idx"
  ON "service_orders" ("providerServiceId");

CREATE INDEX IF NOT EXISTS "order_reviews_createdAt_id_idx"
  ON "order_reviews" ("createdAt" DESC, "id" DESC);

-- Partial index for pending push outbox polling (skips 30 days of sent/failed rows)
CREATE INDEX IF NOT EXISTS "push_outbox_pending_available_idx"
  ON "push_outbox" ("availableAt", "id")
  WHERE "sentAt" IS NULL AND "failedAt" IS NULL;
