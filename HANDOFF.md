# Handoff — Supabase Migration (Section B)

**Last session:** 2026-04-28
**Branch:** `main`, four unpushed commits ahead of origin
**Working directory clean** at handoff

This is a session-scoped scratch doc. Delete it when section B is done.

---

## TL;DR for the next session

The user asked to wire the codebase to Supabase as the real persistence layer. We're partway through. Notifications, profiles, invite links, and auth are migrated. Bookings, addresses, batches, stops, status history, POD, and rider profiles are not.

The user has **not yet verified the auth migration works against the live Supabase project**. That's the immediate next gate before more migration work. See "Where to pick up" below.

---

## What's done (commits on `main`, not pushed)

```
2c8f645 feat(auth): migrate profiles, invites, and auth to Supabase
151dd44 fix(supabase): rewrite RLS policies for direct mobile-client access
cf5129b feat(notifications): repository abstraction with Supabase implementation
07235d4 chore: onboarding cleanup (context files, toolchain pins, PR template)
```

### Architectural pieces in place
- Repository pattern under [backend/src/repositories/](backend/src/repositories/) with abstract base + in-memory + Supabase implementations.
- Global [RepositoriesModule](backend/src/repositories/repositories.module.ts) registers all repositories via factory providers keyed off `USE_IN_MEMORY_STORE`.
- [persistence-mode.ts](backend/src/common/utils/persistence-mode.ts) — single helper that resolves the flag.
- [AuthService](backend/src/modules/auth/auth.service.ts) and [AuthGuard](backend/src/common/guards/auth.guard.ts) branch on mode internally. Memory mode is bit-for-bit unchanged.
- [seed-supabase.ts](backend/scripts/seed-supabase.ts) — `npm run seed:supabase` provisions admin/rider/member, idempotent.
- [rls.sql](backend/supabase/rls.sql) — fully rewritten with `is_admin()`, `current_profile_id()`, `current_rider_profile_id()` helpers; **already applied** to the user's Supabase project.

### Migrated modules
| Module | Repository | Notes |
|---|---|---|
| Notifications | `NotificationRepository` | `notify()` is fire-and-forget so the 17 callers don't ripple |
| Profiles | `ProfileRepository` | Used by AuthService and UserService |
| Invite links | `InviteLinkRepository` | Used by AuthService |

### Still on AppStore (not migrated)
Bookings, addresses, orders, stops, order_status_history, batches, rider_profiles, proof_of_delivery, rider_locations, ai_training_data, system_config, device_tokens.

In Supabase mode these services still call `AppStore` directly and won't persist to Postgres. The app boots and won't crash, but anything beyond auth + notifications is in-memory only.

---

## Where to pick up

**The user said they'd verify auth before more migration.** The agreed plan was: user populates `backend/.env`, runs `npm run seed:supabase`, runs the backend, hits `POST /auth/login` and `GET /notifications` to confirm the round trip works.

**First thing to ask the next session:** "Did you verify the auth flow works against Supabase? If yes, which module next? If no, what's the error?"

If the user hits errors when verifying:
1. Check `backend/.env` actually has the real `SUPABASE_URL`, rotated `SUPABASE_SERVICE_ROLE_KEY`, the anon key, and `USE_IN_MEMORY_STORE=false`. **The local .env on this machine still had `https://example.supabase.co` at last check** — verify before assuming.
2. The Supabase project URL is `https://mynnarkzlrfoetdkqacr.supabase.co` (Singapore region). The service role key was rotated; do not look for it in chat history.
3. RLS is applied. If queries from the backend fail, it's not RLS (service role bypasses) — it's auth or query shape.
4. Common shape error: `auth.admin.createUser` requires the service role key, not anon. If the seed script fails with "User not allowed", the key in `.env` is wrong.

After verification, the migration order agreed with the user is:

1. **Addresses** (recommended next — small, contained CRUD)
2. **Orders + stops + order_status_history** (the meaty one — booking flow + status flow + batch flow all touch these)
3. **Batches + rider_profiles**
4. **POD + Supabase Storage buckets** (this is where storage upload work begins)
5. Drop the in-memory branch entirely

---

## Migration playbook (use this for each new module)

This is the proven recipe from the notifications + profiles migrations:

1. **Define the repository abstract class** in `backend/src/repositories/<entity>.repository.ts`. Use abstract class (NestJS DI prefers it over interface). Methods return Promises.
2. **Implement memory version** `<entity>.repository.memory.ts`. Delegate to existing `AppStore` methods. Return `Promise.resolve(...)`.
3. **Implement Supabase version** `<entity>.repository.supabase.ts`. Pattern:
   - Define a `<Entity>Row` interface matching the SQL column names (snake_case).
   - Write a `rowTo<Entity>` mapper from row → app type.
   - Write a `patchToRow` mapper for updates.
   - Throw `InternalServerErrorException` on `error`, `NotFoundException` on `!data` for required gets.
   - Add the same constructor guard: `if (!supabase.client) throw ...`
4. **Register in [RepositoriesModule](backend/src/repositories/repositories.module.ts)** — copy the factory provider pattern. Add to both `providers` and `exports`.
5. **Update consuming services** to inject the repository abstract, make methods async if not already. Promises auto-resolve through controllers — usually no controller change needed.
6. **Update specs** that referenced the underlying AppStore methods. The pattern from `inMemoryNotificationRepositoryProvider` ([testing.ts](backend/src/repositories/testing.ts)) — extend that file with helpers for new repos.
7. **Run the gauntlet**: `npm test -- --runInBand`, `npm run test:e2e -- --runInBand`, `npm run build`. All three must pass before commit.
8. **Commit** with `feat(<scope>): migrate <entity> to Supabase` style.

### Schema vs types mismatches to watch for
- `Profile` type has `password: string` but `profiles` table has no password column. Memory mode keeps using it; Supabase impl ignores it (returns `password: ''`).
- `Order` type is missing `is_intraday_insertion`, `insertion_type`, `insertion_accepted_by_rider` that exist in SQL. When migrating orders, decide: extend the type or drop the columns. Talk to the user.
- `AiTrainingData` SQL columns are richer than the TS type. Same call needed when AI module is migrated.
- `Batch.cluster_label` is nullable in SQL, required in TS. Either make TS optional or fall back to a sentinel.

---

## Open decisions for the next session

1. **Verify auth before continuing?** User leaned toward yes. Default to "yes" unless they say otherwise.
2. **Order of next migrations.** Agreed sequence above; user can override.
3. **When to drop in-memory mode.** Per [AGENTS.md](AGENTS.md) constraint: don't half-migrate. Once all modules are on Supabase, do it in one PR. Don't leave the codebase with some in-memory and some Supabase forever.
4. **Capstone-blocking gaps not part of section B** but flagged in initial assessment:
   - `forecast.py` (Prophet) and `estimate.py` (XGBoost) don't exist yet
   - Mobile camera/signature/GPS are stubbed (DAY10_CLOSEOUT gaps)
   - No Dockerfile / Railway config (section C of original plan)
   These come after section B per user direction.

---

## Watchouts that burned time last session

- **Windows CRLF / prettier interaction.** Running `npm test` or starting Nest seems to trigger prettier reformatting of files I didn't touch (ai/analytics/auth/etc service files all came back "modified" with cosmetic-only diffs). When you see a wave of unrelated `M` files in `git status`, run `git checkout HEAD -- <files>` to drop the noise before staging. Verify your real changes are still intact afterward.
- **`git stash`** with these CRLF/prettier interactions can fail to pop cleanly. If you stash, expect to manually clean up. Better: don't stash. Commit early and revert if needed.
- **Lint has 16 pre-existing errors** in `test/app.e2e-spec.ts` (unsafe member access on `any`). They are *not* from this work. Don't try to fix them as part of section B; they'll be a separate cleanup PR.
- **`no-floating-promises` is `warn` not `error`** in eslint. The fire-and-forget `void this.repository.create(...)` pattern in NotificationService is intentional and preserves the 17 sync call sites. Don't "fix" it by awaiting unless the user asks for the ripple-through refactor.
- **The user shared a service role key in chat once and rotated it.** Do not echo any service role key back, do not write keys to tracked files, do not run anything against their Supabase from the agent's machine — their `.env` on this filesystem still has placeholder values.
- **`nest build` compiles `scripts/`** into `dist/scripts/`. Not great but harmless. If it bothers a future reader, exclude in tsconfig.

---

## Verification commands (the gauntlet)

```bash
cd backend
npm test -- --runInBand          # 6 suites, 7 tests, all green
npm run test:e2e -- --runInBand  # 1 suite, 2 tests, all green
npm run build                    # nest build, no errors
```

Lint will report 16 pre-existing errors. That's expected. New code shouldn't add to the count — verify with stash-and-compare if unsure.

---

## Key files index

- [backend/src/repositories/](backend/src/repositories/) — all repository abstractions and impls
- [backend/src/repositories/repositories.module.ts](backend/src/repositories/repositories.module.ts) — global DI registration
- [backend/src/common/utils/persistence-mode.ts](backend/src/common/utils/persistence-mode.ts) — flag resolver
- [backend/src/modules/auth/auth.service.ts](backend/src/modules/auth/auth.service.ts) — mode-branched auth
- [backend/src/common/guards/auth.guard.ts](backend/src/common/guards/auth.guard.ts) — mode-branched guard
- [backend/scripts/seed-supabase.ts](backend/scripts/seed-supabase.ts) — Supabase seed
- [backend/supabase/schema.sql](backend/supabase/schema.sql) — applied
- [backend/supabase/rls.sql](backend/supabase/rls.sql) — applied (rewritten in commit 151dd44)
- [backend/supabase/seeds.sql](backend/supabase/seeds.sql) — applied; only has system_config rows. Demo users come from the script, not this file.
- [AGENTS.md](AGENTS.md) — has been kept in sync with each migration step
- [Context Files/RenierExpress_Master_Context_v7.md](Context%20Files/RenierExpress_Master_Context_v7.md) — capstone source of truth
- [Context Files/RenierExpress_DevEnvironment_Setup_v2.md](Context%20Files/RenierExpress_DevEnvironment_Setup_v2.md) — original migration intent

## Initial assessment plan reference

The full A → E plan from the assessment is in the conversation that produced commit `07235d4`. Section A (onboarding) is done. Section B (this work) is in progress. Sections C (Railway hosting), D (CI/lint hooks), E (Prophet/XGBoost + DAY10 gaps) are untouched and explicitly deferred.
