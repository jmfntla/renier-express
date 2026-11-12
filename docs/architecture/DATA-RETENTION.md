# Data retention

Retention ships **off**. An absent `retention_enabled` system config key means
false. Only admins can read or change retention configuration through
`GET /admin/retention` and `PATCH /admin/retention`; it is never exposed through
`GET /settings`. Switching off takes effect before the next class or batch;
an in-flight batch completes.
The existing GPS retention sweep operates independently and is unchanged.

| Setting | Default | Allowed range |
| --- | --- | --- |
| retention_orders_anonymize_after_days | 1825 days | 365-3650 |
| retention_evidence_delete_after_days | 365 days | 30-3650 |
| retention_notifications_delete_after_days | 90 days | 7-3650 |
| retention_auth_codes_delete_after_hours | 24 hours | 1-720 |
| retention_device_tokens_delete_after_days | 90 days | 7-3650 |

Before any personal text is overwritten, its original value is sealed in an
encrypted archive in the same transaction. See
[ENCRYPTED-ARCHIVE.md](ENCRYPTED-ARCHIVE.md). Photos and signatures are deleted,
not archived.

The admin profile's Data retention screen shows the switch, settings, preview,
and last run. Turning on requires confirmation because the changes are permanent.
The switch is saved immediately; number fields are applied with Save. Preview uses
the saved settings, works while switched off, and never changes data.

## What is removed

- Notifications: rows older than the cutoff on `created_at` are deleted.
- Auth codes: rows whose `expires_at` is older than real now minus the configured
  hours are deleted, whether consumed or unused.
- Device tokens: rows older than the cutoff on `updated_at` are deleted.
- Evidence: POD and pickup proofs older than the cutoff on `created_at` have
  their exact photo/signature objects deleted, then successful paths become
  empty strings. Remarks and nullable coordinates are archived encrypted and
  then cleared. Failed paths stay for retry. With no S3 bucket configured, the
  whole evidence class is skipped.
  `created_at` is the real database insertion time; `captured_at` can come from
  the simulated business clock and is never used for aging. Empty paths are
  skipped. Object batches contain at most 50 proof rows.
- Orders: only delivered, cancelled, or returned_to_sender bookings older than
  the cutoff on `created_at` and without `anonymized_at` are anonymized. Recipient
  identity, addresses, item description, handling notes, cancellation reason,
  recipient link and exact coordinates are archived encrypted, then the text is
  removed and coordinates are rounded to two decimals. Item
  photos are deleted by a separate pass over anonymized orders if storage is
  available; otherwise their paths remain for retry on a later run.
  Related stops lose contact/address/remarks and have coordinates rounded;
  history and proof remarks are cleared in the same transaction. The original
  stop, history and proof values go into the same order archive entry first.

Without `ARCHIVE_ENCRYPTION_KEY` the orders and evidence classes are skipped
with `archive_key_missing`, and nothing in them is overwritten or deleted.

POD and pickup rows are **kept**. Reconciliation sums POD `amount_collected`, and
ratings use the POD rider link. Collection shortfall reasons, amounts, fees,
payment statuses, references, sender links, dates, hubs, stop completion and
commissions remain. Profiles, ratings, remittances, and AI training data are
never changed by this service. `anonymized_at` makes order anonymization a one-time
operation. An independent keyset-paginated pass over anonymized orders retries
non-empty item photo paths in batches of 50. Successful object deletes are counted in
`orders.photosDeleted`; failures and missing storage leave paths intact.

## Execution and safeguards

The service ticks every six hours with no boot run and no overlapping runs in
one process. Tests call it explicitly. Each class is processed in transactions
of at most 500 rows for transient deletes and order text anonymization; object
classes use batches of 50. One class failure is recorded and does not stop later
classes. A failed order anonymization batch is retried one order at a time in
separate transactions. Orders that still fail are skipped for this run and counted
in `orders.failed`; subsequent orders continue. Photo retries have their own error
handler and still run if anonymization fails. Orders and their related records share one transaction per order batch.
Object batches are selected without locks, and all S3 calls happen outside
database transactions. A short transaction clears only successfully deleted paths
that still match the selected value, preserving concurrently replaced paths.
In Postgres mode each instance reads `retention_enabled` and all five retention
settings directly from `system_config` through SystemConfigRepository, rather
than trusting its boot-time cache. The switch is read at every run start, before
every class, and at batch boundaries. Cutoffs use fresh DB settings before each
class; preview and the admin GET also read the DB. PATCH writes are awaited in a
transaction and only update the cache after commit; failed saves return 500.
Memory mode continues to use AppStore.

`FOR UPDATE SKIP LOCKED` on row-deletion and order-anonymization selections makes
concurrent instances data-safe. Object selection intentionally has no locks;
exact-key S3 deletion is idempotent, and conditional updates preserve replaced
paths. Counts may double across instances because more than one instance can
delete the same referenced object.

All cutoffs and run timestamps use `ClockService.realNow()`. The simulated
business clock cannot age real customer data. Retention registers no clock
advance handler. In Postgres mode, an open simulation restore point pauses the
whole run (`restore_point_open`); older databases without the restore-point
function are guarded. If the check itself fails, retention skips the run with
`restore_point_check_failed`. The restore point is re-checked before each class
and before each object batch. Detection stops further work and records the pause
on the remaining classes; a batch already in flight completes. Memory mode has no
restore-point check. Rolling back a simulation restore point restores
`system_config`, so a retention switch change made while a point is open is undone
by that rollback. Do not run retention as a substitute for simulation
rollback/teardown.

The S3 bucket is shared with ML models. Retention never lists or deletes prefixes.
It sends only `DeleteObjectCommand` for an exact DB-referenced path under one of
`pod-photos`, `signatures`, `pickup-photos`, or `item-photos`. A failed storage
delete never blanks its path. Paths must match `^[A-Za-z0-9][A-Za-z0-9._/-]*$`
and must not contain `..`, `//`, `://`, or a backslash. Invalid paths produce no S3
call, remain unchanged, and are counted as `skippedInvalidPath` in evidence or
orders. A proof row containing an invalid path is skipped as a whole. Keyset
cursors advance past rejected rows. Valid simulated `sim/...` paths are handled
the same way.

`POST /admin/retention/preview` counts candidate rows in each class, including
proof rows (not individual objects). Counts are candidates even when evidence
storage or the archive key is unavailable; execution will record that skip. `POST /admin/retention/run`
returns 409 with `Data retention is switched off.` while off. Every enabled run,
including a simulation pause, writes `retention_last_run` in system config with real
start/finish times, enabled state, class counts, failures and skip reasons.
Disabled ticks leave `retention_last_run` untouched and update
`retention_last_check = { at, skippedReason: 'disabled' }`, returned by the admin
GET endpoint as `lastCheck`. The mobile Last run section continues to show the last
real run, or Not run yet. Admin UI translates skips to Switched off, Paused during
a simulation test, Photo storage is not set up, Paused: could not check for a
simulation test, or Paused: the archive key is not set up.

The DTO and runtime reads share one bounds table. Stored settings that are not
integers within their allowed range fall back to the default and log a warning.

## Sweep indexes

Migration 0014 adds these indexes with `IF NOT EXISTS`:

- `orders_retention_created_at_idx`: orders(created_at), where anonymized_at IS NULL.
- `notifications_created_at_idx`: notifications(created_at).
- `device_tokens_updated_at_idx`: device_tokens(updated_at).
- `auth_codes_expires_at_idx`: auth_codes(expires_at).
- `proof_of_delivery_created_at_idx`: proof_of_delivery(created_at).
- `proof_of_pickup_created_at_idx`: proof_of_pickup(created_at).
