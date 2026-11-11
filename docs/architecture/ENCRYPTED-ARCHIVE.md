# Encrypted booking archive

When data retention removes personal text from an old booking or proof record,
it first seals the original values in an encrypted archive, in the same database
transaction as the overwrite. Archive entries are kept indefinitely. Any
approved, active administrator can unlock one booking at a time by giving a
reason, and every unlock attempt that reaches the ciphertext is recorded and
visible to administrators.

Photos and signatures are not archived. Retention deletes those storage objects
exactly as described in [DATA-RETENTION.md](DATA-RETENTION.md).

## What is archived

Each entry is one row in `encrypted_archives` (migration
`backend/db/migrations/0016_encrypted_archive.sql`), unique on
`(subject_type, subject_id)` and linked to its booking through `order_id`. The
plaintext is JSON; its shapes are defined in
`backend/src/common/crypto/archive-payload.ts`.

- `order` (subject id = order id), written by order anonymization for every
  anonymized booking:
  - `order`: `recipientName`, `recipientContact`, `recipientId`,
    `pickupAddress`, `dropoffAddress`, the exact `pickupLatitude`,
    `pickupLongitude`, `dropoffLatitude` and `dropoffLongitude`,
    `itemDescription`, `handlingNotes`, `cancellationReason`.
  - `stops`: every stop of the booking with `stopId`, `stopType`,
    `contactName`, `contactNumber`, `address`, `riderRemarks` and the exact
    `latitude` and `longitude`.
  - `statusHistory`: only history rows that had remarks, with `id`,
    `toStatus`, `createdAt` and `remarks`.
  - `proofOfDeliveryRemarks` / `proofOfPickupRemarks`: proof remarks still
    present when the order was anonymized (the evidence sweep may have archived
    and cleared them earlier). Several proofs for one booking are joined with a
    newline, oldest first; `null` when there were none.
- `proof_of_delivery` / `proof_of_pickup` (subject id = proof row id), written
  by the evidence sweep for each proof row it clears: `remarks`, `latitude`,
  `longitude`. A row whose remarks and coordinates are all empty gets no entry.

Order anonymization locks the stops, history rows with remarks and proof rows
with remarks of the batch (`FOR UPDATE`), on top of the orders already locked
by the batch selection. The evidence sweep re-reads each proof row with
`FOR UPDATE` and seals it only when its photo or signature path still matches
the object that was just deleted. The entry is inserted with
`ON CONFLICT (subject_type, subject_id) DO NOTHING`, so a retry keeps the first
original. Only then are the fields overwritten. If sealing or inserting fails,
the transaction rolls back and nothing is overwritten. Retention never
overwrites a field without archiving it.

## Encryption

`ArchiveCipher` (`backend/src/common/crypto/archive-cipher.ts`, provided by the
global `ArchiveCryptoModule`) encrypts each entry with AES-256-GCM from
`node:crypto`, a random 12-byte nonce and a 16-byte authentication tag. The
additional authenticated data is `<subject_type>:<subject_id>:<order_id>`, so a
ciphertext copied onto another record, or a row whose `order_id` is changed to
another booking, fails to decrypt instead of showing one booking's recipient
under another. The row stores `key_id`, `nonce`,
`ciphertext` and `auth_tag`; the database never sees the key or the plaintext.
Keys and plaintext are never logged and never appear in error messages.

| Variable | Meaning |
| --- | --- |
| `ARCHIVE_ENCRYPTION_KEY` | Base64 of exactly 32 bytes. Seals new entries. |
| `ARCHIVE_ENCRYPTION_KEY_ID` | Id stored with each new entry. Empty or unset means `k1`. |
| `ARCHIVE_ENCRYPTION_PREVIOUS_KEYS` | Optional `id:base64,id:base64` list of retired keys, used only to open older entries. |

Key ids may contain letters, digits, `.`, `_` and `-`, at most 64 characters.
A setting that is present but malformed throws when the cipher is constructed,
which aborts boot: a key that is not valid base64, does not decode to 32 bytes,
an invalid key id, a previous-keys item without `id:`, or the same id configured
twice (including the current id repeated in the previous keys). Running with a
bad key would seal entries nobody can open. An absent or empty key does not
abort boot, because retention ships off; see "Without a key".

## Key setup on Railway

1. Generate a key on your machine: `openssl rand -base64 32`.
2. In the Railway API service, open Variables and add
   `ARCHIVE_ENCRYPTION_KEY` with that value. Leave `ARCHIVE_ENCRYPTION_KEY_ID`
   unset to use `k1`, or set your own id.
3. Store a second copy offline (for example a password manager entry plus a
   printed copy kept somewhere safe) before switching retention on. The Railway
   variable is otherwise the only copy.
4. Redeploy. The next retention run should no longer report
   `archive_key_missing` for orders and evidence.

Losing every copy of a key makes every entry sealed with it unreadable forever.
Leaking a key exposes every archived recipient sealed with it. Treat it like
`JWT_SECRET` or the database password, and never put it in `mobile/.env`,
which is bundled into the APK.

## Rotation

1. Generate a new key and pick a new id, for example `k2`.
2. Add the current key to `ARCHIVE_ENCRYPTION_PREVIOUS_KEYS` as
   `k1:<old base64>`, comma separated from any entries already there.
3. Set `ARCHIVE_ENCRYPTION_KEY` to the new key and `ARCHIVE_ENCRYPTION_KEY_ID`
   to the new id, then redeploy.
4. Back up the new key offline the same way.

New entries are sealed with the new key. Older entries stay readable as long as
their key id is in `ARCHIVE_ENCRYPTION_PREVIOUS_KEYS`. There is no
re-encryption job yet, so a retired key must be kept for as long as entries
sealed with it exist; removing it makes those entries fail to decrypt (500,
recorded as `failed`).

## Unlocking

The admin booking detail (`GET /bookings/:id` called by an admin) carries
`anonymizedAt` (`null` until retention anonymized the booking) and `hasArchive`
(at least one archive entry exists for the booking). Members and riders never
receive either field. When `anonymizedAt` is set the app shows an Archived
details card on the admin booking detail; with an archive it offers Unlock
archived details, which asks for a reason. Bookings anonymized before the
archive existed show the card without the button.

`POST /admin/bookings/:id/archive/unlock` with `{ "reason": "..." }`
(`backend/src/modules/archive/`) requires the admin role and is throttled to
10 requests per 60 seconds. The caller is re-read and must still be an active,
approved, non-deleted admin. The reason is trimmed and must then be 10 to 500
characters; it is stored trimmed.

The 200 response:

```
{ orderId, referenceCode, unlockedAt,
  order: { recipientName, recipientContact, recipientId, pickupAddress, dropoffAddress,
           pickupLatitude, pickupLongitude, dropoffLatitude, dropoffLongitude,
           itemDescription, handlingNotes, cancellationReason } | null,
  stops: [ { stopId, stopType, contactName, contactNumber, address, riderRemarks, latitude, longitude } ],
  statusHistory: [ { id, toStatus, createdAt, remarks } ],
  proofOfDelivery: { remarks, latitude, longitude } | null,
  proofOfPickup: { remarks, latitude, longitude } | null,
  archivedAt: { order, proofOfDelivery, proofOfPickup } }
```

`unlockedAt` is the time of the audit row. `archivedAt` gives the time each
entry was sealed, or `null`. `proofOfDelivery` comes from the evidence entry
when there is one, with its remarks falling back to the order entry's
`proofOfDeliveryRemarks`; without an evidence entry it is
`{ remarks, latitude: null, longitude: null }` from the order entry, or `null`
when that has no remarks. `proofOfPickup` works the same way. Only the listed
fields are returned, whatever else a payload carries.

| Status | Message | Recorded |
| --- | --- | --- |
| 200 | - | `opened` |
| 400 | `Enter a reason of at least 10 characters.` (also for over 500) | nothing |
| 400 | `That booking link is not valid.` | nothing |
| 403 | Member or rider caller (role guard) | nothing |
| 403 | `Only an active, approved administrator can unlock archived details.` | nothing |
| 404 | `This booking has no archived details.` (no such booking, or no entries) | nothing |
| 503 | `Archived details cannot be opened because the archive key is not set up.` | nothing |
| 500 | `Archived details could not be decrypted.` | `failed` |

The 503 applies when no key at all is configured, neither current nor previous.
A 500 means an entry failed authentication or its key id is not configured.
The server logs the order id, subject and key id only, never the payload or the
key. Decrypted values are returned in the response and never written back to
the booking. The app keeps them in widget state only until the admin presses
Hide, leaves the screen or the card is disposed. No notification is sent.

## Unlock audit

Every attempt that reaches decryption writes an `archive_unlocks` row with the
booking, admin, reason and outcome (`opened` or `failed`).
`GET /admin/bookings/:id/archive/unlocks` (admin; the same approved, active,
not-deleted check as unlock, else 403) returns
`[{ id, adminId, adminName, reason, outcome, createdAt }]`, newest first. The
app lists it under Unlock history on the booking, with `Failed` on failed
attempts. A deleted admin appears under the anonymized profile name.

## Without a key

When `ARCHIVE_ENCRYPTION_KEY` is not set, the orders and evidence retention
classes are skipped with reason `archive_key_missing`, recorded in
`retention_last_run` like other skips, and a warning is logged. Nothing in those
classes is overwritten or deleted, including photos. The key check comes before
the photo storage check, so evidence reports `archive_key_missing` even when
storage is also missing. Notifications, auth codes and device tokens are still
swept. Preview still counts candidates. The admin Data retention screen shows
`Paused: the archive key is not set up.` Unlock returns 503 unless a previous key
can still open the entries.

## Account deletion and member export

Approving an account deletion leaves `encrypted_archives` and `archive_unlocks`
untouched: the archive belongs to the booking, which deletion keeps. `GET
/me/export` does not include archive data.

## Simulation and tests

Migration 0016 adds both tables to `renier_sim_tracked_tables()` and attaches
the journal triggers if a restore point is already open, so rolling back a
restore point removes archive and unlock rows created after it. Teardown by tag
deletes archive entries of seeded orders and unlock rows on seeded orders or by
seeded admins. The Postgres test harness truncates every table, these included.

## Legal note

Encrypted personal data is still personal data. Keeping it indefinitely,
keeping it after account deletion and leaving it out of member exports are
product decisions that need a legal review before retention is switched on in
production.
