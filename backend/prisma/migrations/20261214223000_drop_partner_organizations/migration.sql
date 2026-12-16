BEGIN;
SET LOCAL lock_timeout = '10s';

LOCK TABLE provider_profiles, provider_applications, service_orders,
  provider_calendar_blocks, order_reviews, chat_conversations,
  provider_operational_notifications, provider_members, provider_member_services,
  provider_member_working_hours, provider_member_time_offs,
  provider_member_availability_sessions, provider_member_verifications,
  provider_member_documents, provider_member_verification_revisions,
  provider_member_invitations IN ACCESS EXCLUSIVE MODE;

-- Fail closed if the database still contains organization data. The individual
-- owner rows were mirrors of provider_profiles.userId.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM provider_profiles WHERE "providerType" <> 'INDIVIDUAL')
    OR EXISTS (SELECT 1 FROM provider_applications
      WHERE "providerType" <> 'INDIVIDUAL' OR "organizationName" IS NOT NULL
        OR "taxCode" IS NOT NULL OR "businessRegistrationNumber" IS NOT NULL
        OR "registeredAddress" IS NOT NULL OR "representativeName" IS NOT NULL)
    OR EXISTS (SELECT 1 FROM provider_members m JOIN provider_profiles p ON p.id=m."providerId"
      WHERE m.role <> 'OWNER' OR m.status <> 'ACTIVE'
        OR m."userId" <> p."userId" OR m."membershipVersion" <> 1)
    OR EXISTS (SELECT 1 FROM provider_member_invitations)
    OR EXISTS (SELECT 1 FROM provider_member_services)
    OR EXISTS (SELECT 1 FROM provider_member_working_hours)
    OR EXISTS (SELECT 1 FROM provider_member_time_offs)
    OR EXISTS (SELECT 1 FROM provider_member_availability_sessions)
    OR EXISTS (SELECT 1 FROM provider_member_verifications)
    OR EXISTS (SELECT 1 FROM provider_member_documents)
    OR EXISTS (SELECT 1 FROM provider_member_verification_revisions)
    OR EXISTS (SELECT 1 FROM service_orders WHERE "assignedMemberId" IS NOT NULL
      OR "assignedMemberVersion" IS NOT NULL OR "assignedMemberUserId" IS NOT NULL
      OR "assignedMemberName" IS NOT NULL OR "assignedMemberAvatarUrl" IS NOT NULL)
    OR EXISTS (SELECT 1 FROM order_reviews WHERE "memberId" IS NOT NULL)
    OR EXISTS (SELECT 1 FROM provider_calendar_blocks WHERE "memberId" IS NOT NULL)
    OR EXISTS (SELECT 1 FROM chat_conversations WHERE "bookingOrderId" IS NOT NULL
      OR "scopeKey" <> 'CONSULTATION')
    OR EXISTS (SELECT 1 FROM provider_operational_notifications
      WHERE event NOT IN ('WALLET_LOW_BALANCE', 'PROVIDER_SUSPENDED'))
  THEN
    RAISE EXCEPTION 'Organization data exists. Resolve it before removing the organization schema.';
  END IF;
END $$;

DROP TRIGGER provider_close_member_sessions ON provider_profiles;
DROP TRIGGER user_close_member_sessions ON users;
DROP TRIGGER provider_member_account_operation_notification ON users;
DROP TRIGGER calendar_member_assignment_check ON provider_calendar_blocks;

ALTER TABLE service_orders
  DROP COLUMN "assignedMemberId",
  DROP COLUMN "assignedMemberVersion",
  DROP COLUMN "assignedMemberUserId",
  DROP COLUMN "assignedMemberName",
  DROP COLUMN "assignedMemberAvatarUrl";

ALTER TABLE provider_calendar_blocks
  DROP CONSTRAINT calendar_no_overlap,
  DROP COLUMN "memberId",
  ADD CONSTRAINT calendar_no_overlap
    EXCLUDE USING gist ("providerId" WITH =, tsrange("startAt", "endAt", '[)') WITH &&)
    WHERE ("active");

ALTER TABLE order_reviews
  DROP COLUMN "memberId",
  DROP COLUMN "membershipVersion",
  DROP COLUMN "memberDisplayName",
  DROP COLUMN "memberAvatarUrl";

ALTER TABLE chat_conversations
  DROP COLUMN "bookingOrderId",
  DROP COLUMN "scopeKey";
CREATE UNIQUE INDEX "chat_conversations_customerId_providerId_key"
  ON chat_conversations ("customerId", "providerId");

ALTER TABLE provider_operational_notifications
  DROP CONSTRAINT provider_operational_event_check,
  DROP COLUMN "memberId",
  DROP COLUMN "membershipVersion",
  ADD CONSTRAINT provider_operational_event_check CHECK (event IN ('WALLET_LOW_BALANCE', 'PROVIDER_SUSPENDED'));

ALTER TABLE provider_applications
  DROP COLUMN "organizationName",
  DROP COLUMN "taxCode",
  DROP COLUMN "businessRegistrationNumber",
  DROP COLUMN "registeredAddress",
  DROP COLUMN "representativeName";
ALTER TABLE provider_profiles DROP COLUMN "acceptingMemberOrders";

DROP TABLE provider_member_verification_revisions, provider_member_documents,
  provider_member_verifications, provider_member_services, provider_member_working_hours,
  provider_member_time_offs, provider_member_availability_sessions,
  provider_member_invitations, provider_members, provider_account_signals;

DROP FUNCTION check_calendar_member_assignment(), check_member_service_organization(),
  close_ineligible_member_sessions(), close_organization_member_sessions(),
  close_user_member_sessions(), notify_provider_member_status(), notify_member_account_status();

ALTER TYPE "ProviderType" RENAME TO "OldProviderType";
CREATE TYPE "ProviderType" AS ENUM ('INDIVIDUAL');
ALTER TABLE provider_profiles ALTER COLUMN "providerType"
  TYPE "ProviderType" USING "providerType"::text::"ProviderType";
ALTER TABLE provider_applications ALTER COLUMN "providerType"
  TYPE "ProviderType" USING "providerType"::text::"ProviderType";
DROP TYPE "OldProviderType", "ProviderMemberRole", "ProviderMemberStatus",
  "ProviderMemberInvitationStatus", "ProviderMemberVerificationStatus";

DROP TRIGGER order_member_assignment_check ON service_orders;
DROP FUNCTION check_order_member_assignment();
CREATE FUNCTION check_order_provider_snapshot() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF ROW(NEW."providerDisplayName", NEW."providerAvatarUrl")
    IS DISTINCT FROM ROW(OLD."providerDisplayName", OLD."providerAvatarUrl") THEN
    RAISE EXCEPTION 'Order provider snapshots are immutable' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER order_provider_snapshot_guard
  BEFORE UPDATE OF "providerDisplayName", "providerAvatarUrl" ON service_orders
  FOR EACH ROW EXECUTE FUNCTION check_order_provider_snapshot();

CREATE OR REPLACE FUNCTION check_order_cash_receipt() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND (OLD."cashCollectedAmount" IS NOT NULL OR OLD."cashCollectedAt" IS NOT NULL OR OLD."cashCollectedByUserId" IS NOT NULL)
    AND ROW(NEW."cashCollectedAmount", NEW."cashCollectedAt", NEW."cashCollectedByUserId")
    IS DISTINCT FROM ROW(OLD."cashCollectedAmount", OLD."cashCollectedAt", OLD."cashCollectedByUserId") THEN
    RAISE EXCEPTION 'Cash receipt is immutable' USING ERRCODE = '23514';
  END IF;
  IF NEW."cashCollectedAmount" IS NOT NULL AND (TG_OP = 'INSERT' OR OLD."cashCollectedAmount" IS NULL)
    AND NEW."cashCollectedByUserId" IS DISTINCT FROM
      (SELECT p."userId" FROM provider_profiles p WHERE p.id = NEW."providerId") THEN
    RAISE EXCEPTION 'Cash collector must be the provider' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION enforce_order_review_attribution() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE o service_orders%ROWTYPE;
BEGIN
  IF TG_OP = 'UPDATE' AND ROW(NEW."orderId", NEW."customerId", NEW."providerId")
    IS DISTINCT FROM ROW(OLD."orderId", OLD."customerId", OLD."providerId") THEN
    RAISE EXCEPTION 'Review attribution is immutable' USING ERRCODE = '23514';
  END IF;
  SELECT * INTO o FROM service_orders WHERE id = NEW."orderId" FOR SHARE;
  IF NOT FOUND OR o.status::text <> 'COMPLETED'
    OR ROW(NEW."customerId", NEW."providerId") IS DISTINCT FROM ROW(o."customerId", o."providerId") THEN
    RAISE EXCEPTION 'Review must match its completed order' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION check_chat_booking_context() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND ROW(NEW."customerId", NEW."providerId")
    IS DISTINCT FROM ROW(OLD."customerId", OLD."providerId") THEN
    RAISE EXCEPTION 'Chat context is immutable' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION check_order_chat_link() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW."conversationId" IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM chat_conversations c WHERE c.id = NEW."conversationId"
      AND c."customerId" = NEW."customerId" AND c."providerId" = NEW."providerId"
  ) THEN
    RAISE EXCEPTION 'Order chat must match the order parties' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION guard_provider_operation_recipient() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND OLD."streamSequence" IS NOT NULL AND NEW."streamSequence" IS DISTINCT FROM OLD."streamSequence" THEN
    RAISE EXCEPTION 'Notification stream sequence is immutable' USING ERRCODE = '23514';
  END IF;
  IF TG_OP = 'UPDATE' AND ROW(NEW."providerId", NEW."userId", NEW.event, NEW."createdAt")
    IS DISTINCT FROM ROW(OLD."providerId", OLD."userId", OLD.event, OLD."createdAt") THEN
    RAISE EXCEPTION 'Operational notification context is immutable' USING ERRCODE = '23514';
  END IF;
  IF TG_OP = 'INSERT' AND NOT EXISTS (
    SELECT 1 FROM provider_profiles WHERE id = NEW."providerId" AND "userId" = NEW."userId"
  ) THEN
    RAISE EXCEPTION 'Operational notification belongs to provider owner' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END $$;

COMMIT;

