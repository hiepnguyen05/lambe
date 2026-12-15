-- Run only in the data cleanup release after archiving media identifiers and verifying backup restoration.
BEGIN;
DROP TABLE "feed_posts",
  "feed_moderation_decisions",
  "feed_moderation_appeals",
  "feed_post_media",
  "feed_engagements",
  "feed_cache_state",
  "feed_cache_events",
  "feed_media_cleanup",
  "feed_post_services",
  "feed_likes",
  "feed_saves",
  "provider_follows",
  "feed_comments",
  "feed_reports",
  "feed_blocked_media",
  "feed_notices",
  "feed_comment_reports";
DROP FUNCTION IF EXISTS enforce_feed_authorship();
ALTER TABLE provider_profiles DROP COLUMN "feedPostingBlocked", DROP COLUMN "feedPostingBlockReason";
DROP TYPE "FeedPostStatus", "FeedModerationStatus", "FeedRecommendationStatus", "FeedOrganizationReviewStatus", "FeedMediaKind", "FeedReportReason", "FeedReportResolution";
COMMIT;
