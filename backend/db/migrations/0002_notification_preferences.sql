-- Per-user notification channel preferences (X5).
--
-- These were previously held only in AppStore's in-memory Map, so every
-- backend restart silently reset every user's push/in-app toggles back to the
-- defaults. Postgres is now the source of truth: AppStore hydrates from this
-- table on boot and write-through persists every change, mirroring how
-- system_config is handled.
--
-- One row per profile; `preferences` holds the whole
-- Record<NotificationCategory, {inApp, push}> object so adding a category
-- later needs no schema change (unknown keys are ignored, missing keys fall
-- back to the defaults in app.store.ts).

CREATE TABLE notification_preferences (
  profile_id UUID PRIMARY KEY REFERENCES profiles(id) ON DELETE CASCADE,
  preferences JSONB NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
