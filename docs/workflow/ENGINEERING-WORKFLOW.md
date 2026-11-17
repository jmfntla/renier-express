# Renier Express - Engineering Workflow (as practiced)

**Written:** 2026-11-17
**Status:** descriptive. This records how the project has actually been built,
fixed, extended and shipped, extracted from the repository history and from the
Claude Code session transcripts. Section 9 lists where practice is still ad hoc.

It replaces `DEV-TEST-DEPLOY-WORKFLOW.md` (2026-06-13) as the workflow reference.
That document describes a plan made before CI, Railway, Postgres and the QA
suite existed, and still refers to Supabase and the sandbox scripts.

---

## 1. Evidence base

| Source | Size |
|---|---|
| Git history (`renier-express`) | 492 commits, 2026-04-23 to 2026-11-17, 3 authors |
| Pull requests | 160 (152 merged, 8 closed) |
| Release tags | `mobile-v1.0.0` to `mobile-v1.0.22` (23 tags) |
| Claude Code sessions | 125 transcripts, 786 MB, 2026-08-27 to 2026-11-17 |
| - main repo | 106 sessions (3 of them in worktrees) |
| - web repo (`renier-express-web`) | 18 sessions |
| - visual-refresh worktree | 1 session |
| Persistent agent memory | 29 notes |

Limits of the evidence:

- No session transcripts exist for April to late August. That period was built
  on another machine and partly with other tools (the history has a commit
  titled "death of codex" and a `HANDOFF.md`). Section 2 reconstructs it from
  git only.
- 5 sessions are duplicates created by forking a conversation, so some prompts
  are counted twice.
- Session counts measure activity, not effort. One session ranged from 7 KB to
  114 MB.

---

## 2. How the project was created (timeline)

| Phase | Dates | What happened | How it was worked |
|---|---|---|---|
| 0. Scaffold | Apr 23 - May 1 | "Initial Sprint 1 baseline", `AGENTS.md` on day one, module-by-module migration to Supabase | Solo, agent-assisted. Mixed commit style: conventional commits next to "blabla", "3am" |
| 1. Team sprint | May 2 - May 31 | Three contributors on personal branches (`neil`, `justinn`), PRs 1-18 | Long-lived personal branches merged into `main`, manual merges, timestamp commit messages |
| 2. Quiet period | Jun - Aug | 41 commits. Workflow plan written (Jun 13). Aug 5: migrate off Supabase to Postgres + self-hosted auth, first CI, Dockerfile, Railway | Solo. First `feat/` branches and a `dev` integration branch |
| 3. Hardening | Sep (139 commits, 58 PRs) | New machine setup, APK release pipeline, simulation harness, QA objective suite, a wave of defect fixes, email auth | One Claude session per task, `fix/*` and `feat/*` branches into `dev`, then `dev` into `main` |
| 4. Tester feedback | Oct (97 commits, 38 PRs) | Tester test cases (TC-001..), device automation, web app brought in line, `dev` retired (last PR into `dev`: Oct 17) | Investigate-then-handoff prompts, Codex subagents, PRs straight into `main` |
| 5. Polish and compliance | Nov (134 commits, 31 PRs) | Visual refresh, brand rollout, coverage areas, booking edits, retention, archive, account deletion, 11 releases | Orchestrated multi-agent work in git worktrees, auto-fix on PRs |

Structural decisions that shaped everything after:

1. `AGENTS.md` existed from the first day and is refreshed after each large
   change. It is the agents' entry point.
2. Persistence sits behind repository interfaces. This made the Supabase to
   Postgres move possible in one PR (#26).
3. Staging on Railway is the system of record. Local backends exist only to
   write backend code.
4. Silent fallbacks were removed on purpose (missing `DATABASE_URL` or
   `API_BASE_URL` aborts). Several early defects were builds that looked fine
   while running on a fallback.

---

## 3. Roles and tools

| Actor | What it does |
|---|---|
| Owner | Product decisions, defect intake, merge approval, device handling (plugging in, unlocking, signing in), secrets and console work (Firebase, Brevo, Google Cloud, Railway variables) |
| Testers | Send defects as chat notes (often mixed Filipino/English), screenshots, or formal test cases (`TC-0xx`, defect spreadsheets) |
| Lead agent session (Claude Code) | Investigates, plans, implements or orchestrates, verifies, commits, opens PRs, cuts releases |
| Subagents | Claude subagents (92 general-purpose, 11 explore calls) and Codex CLI workers (41 delegated calls, used in 18 sessions) for parallel implementation |
| GitHub Actions | CI gate, staging deploy, APK release |
| Railway | Hosts API, Postgres and the web app. Deploys from `main` |
| QA handset | Samsung Galaxy A51 over ADB (used in 22 sessions) for real-device verification and screenshots |

What the sessions actually ran (count of sessions that used it, out of 125):

| Activity | Sessions |
|---|---|
| `git commit` / `git push` | 70 / 68 |
| Railway CLI | 63 |
| `flutter test` / `flutter analyze` | 52 / 47 |
| Backend `npm test` | 50 |
| Calls against the staging API | 48 |
| `git worktree` | 42 |
| `gh pr create` | 37 |
| CI run inspection (`gh run`) | 27 |
| `psql` / Docker (local Postgres) | 24 / 24 |
| ADB | 22 |
| Codex CLI | 18 |
| Subagent orchestration | 15 |
| `git tag` (releases) | 12 |

---

## 4. The core loop

Every change, whatever its size, has followed the same shape:

```
intake -> investigate -> (plan + decisions) -> implement on its own branch
       -> verify -> PR -> CI -> merge -> auto-deploy backend -> (mobile release)
       -> record what was learned
```

House rules that hold across all of it:

- **One task, one session, one branch.** The fix for a defect lives in a session
  whose first prompt is the complete defect brief.
- **Branch names:** `fix/<area>`, `feature/<area>` (also `feat/`), `chore/<area>`,
  `docs/<area>`, `test/<area>`. Releases use `chore/mobile-vX.Y.Z`.
- **Commits contain only that task's changes.** The main checkout often holds
  someone else's uncommitted work, so the standing instruction is "include only
  the changes made in this session" and, when files overlap, isolate in a
  worktree.
- **Conventional commit subjects** since September (`fix(batch): ...`). Since
  2026-10-14: no Claude co-author trailer and no "Generated with" line.
- **PRs target `main`.** Until 2026-10-17 they targeted `dev`, which was merged
  to `main` in batches. That step was dropped.
- **Review is CI.** Median time from PR open to merge is 3 minutes. There is no
  human code review; the gates in section 6 are the review.
- **The owner approves merges.** The agent merges only when told to in that turn.

---

## 5. Playbooks

### 5.1 Fixing a defect

Defects arrive through four channels:

| Channel | Example | First step |
|---|---|---|
| Runtime log from staging | A Nest stack trace pasted from Railway | Fix, then "find adjacent bugs of the same kind" |
| Tester note or screenshot | "button text too tight", marked-up photos | Investigate template (below) |
| Formal test case | `TC-003: Back navigation ... Status: Failed` | Investigate template, or "carry out this test case" |
| Automated QA failure | `RX-O9-TC-08` latency over 3 s | A defect brief written by the QA session |

Steps:

1. **Investigate in a throwaway session.** Use the investigate template
   (section 7.1). It confirms the behaviour, names the cause with `file:line`,
   lists consumers and checks that will fail, and outputs a self-contained
   implementation prompt. It edits nothing.
2. **Answer open decisions.** The template asks for implementation preferences
   before finalising. Product rules get decided here (for example: parcel limit
   2 kg and 100 cm per side, applied to app rule, FAQ and guidelines together).
3. **Implement in a fresh session** from the implementation prompt. The brief
   demands: reproduce first, a test that fails without the fix, new rules as
   named predicates with a comment, an explicit out-of-scope list.
4. **Verify at the right layer** (section 6). UI defects are checked on the
   handset, not only in widget tests.
5. **Commit to its own branch, push, open the PR**, turn on auto-fix so CI
   failures and conflicts are handled without a round trip.
6. **Merge, deploy, release** (5.5, 5.6) and re-test on the deployed build.

Two refinements that proved their worth:

- **Ask for siblings.** After fixing one `localeCompare` crash the next prompt
  was "find any adjacent bugs". It found the same class of bug elsewhere and
  led to the Postgres integration job in CI.
- **A wrong test is also a defect.** Several QA failures were tests that a
  feature had outgrown. Those got their own briefs and branches
  (`test/sms-deep-link`) instead of being silenced.

### 5.2 Fixing a batch of defects

Used for the September device audit (`docs/assessment/QA-FIX-PLAN-2026-09-08.md`)
and the October/November tester rounds.

1. Collect findings into one plan document.
2. **Group by the module or file that will change, not by severity**, so that a
   later fix does not rework an earlier one.
3. Split into waves. One session per wave, same prompt each time: read the
   wave, read the surrounding logic fully, plan, implement, background agents
   allowed.
4. After each wave: "verify the fixes actually addressed the problems".
5. One branch per plan (`fix-list-20260908`) with descriptive commits per wave,
   then one PR.
6. Items that need the owner (secrets, console settings) are called out
   separately. This was missed once (item F51) and is now asked for up front.

### 5.3 Implementing a feature

1. **Plan before code.** The opening prompt asks for a plan and, for larger
   work, research into how others solve it ("industry best practices closely
   resembling our situation"). Plans are discussed in chat; formal plan mode was
   used 3 times in 125 sessions.
2. **Settle decisions and constraints.** Typical ones: fail-safe behaviour
   (coverage areas must never leave an area without a rider), what must be
   removable before production (simulation harness), what the owner has to
   configure by hand.
3. **Start from current `main`**, in a worktree when the main checkout is busy.
4. **Implement or orchestrate.** Small features are built in the session. Large
   ones are split into independent parts and given to subagents (5.4).
5. **Keep contracts stable.** Extend the existing module; add a migration under
   `backend/db/migrations/`; map every new field in the Postgres repository
   (unmapped fields are dropped silently and unit tests still pass).
6. **Update the checks that track the surface.** New routes need an entry in
   `qa/src/data/access-matrix.ts` or the access-drift job fails on `main`.
7. **Document the feature** in `docs/architecture/<FEATURE>.md` and add one
   line to `AGENTS.md` under "Current Implementation State".
8. PR, auto-fix, merge. **Deploy the backend before the APK** when the app
   depends on new endpoints.

Risky or unproven work stays off `main` deliberately. The visual refresh lived
on `feature/visual-refresh` in its own worktree, was distributed as a separate
APK, tested on the handset, and only then promoted by PR.

### 5.4 Orchestrating subagents

Used for whole-app passes (reskin, plain-language pass, modal-to-screen
refactor, logo rollout, retention/archive/deletion).

1. The lead session writes or receives a plan document with line items.
2. It checks the latest code first (local vs remote).
3. Each independent item goes to a worker with its own worktree and a brief
   that stands alone. Two writers never touch the same files.
4. The owner chooses the worker type per task. The pattern that settled:
   Codex CLI for bulk implementation, Claude subagents for investigation,
   checking and anything needing judgement.
5. **The lead verifies each result against the plan, not against the worker's
   report**, and runs the regression suite itself.
6. **The lead watches the workers.** Stalled or slow agents are corrected or
   replaced. This became a standing rule on 2026-11-16 after two sessions sat
   idle on stuck jobs.
7. When usage limits approach: estimate a stop point, stop the agents safely,
   write a handoff prompt in the session.

### 5.5 Deploying the backend

1. Merge to `main`.
2. `Deploy staging (Railway)` runs when backend paths change: a test gate, then
   the Railway deploy. Railway builds `backend/Dockerfile` and waits for
   `/health` (`backend/railway.json`).
3. Migrations run at boot (`MIGRATE_ON_BOOT`, forward-only).
4. Confirm against the live API (a `curl` on the changed endpoint or
   `/admin/.../status`), not by reading the deploy log.
5. New environment variables are set by the owner in Railway
   (`ARCHIVE_ENCRYPTION_KEY`, `FIREBASE_*`, `BREVO_*`, download token).

The VPS deploy workflow is disabled, not deleted. There is one environment:
staging is what users and testers hit.

### 5.6 Releasing the mobile app

1. Check that `main` CI is green, including the access-drift job.
2. In a worktree, bump the version name in `mobile/pubspec.yaml` on
   `chore/mobile-vX.Y.Z`. Open the PR.
3. Owner says "merge and tag". Merge, then tag the merge commit
   `mobile-vX.Y.Z` and push the tag.
4. `Release Mobile APK` builds the signed APK and publishes the GitHub release.
5. The backend `/download` page (also reachable through the web app domain)
   picks the release up within its 5-minute cache. Check that the page shows
   the new version.
6. Release notes list the changes since the previous tag.

23 releases in 10 weeks; 11 of them in November. Known traps: Flutter is pinned
in CI and the release workflow (3.47.9) and must move together with Gradle/AGP;
a failed build leaves a dead tag (`mobile-v1.0.20`), so bump again instead of
retagging; the release keystore has a single copy.

### 5.7 Test data on staging

1. Open a restore point in the simulation harness.
2. Seed with the scenario seeder (`tagged` for invisible test rows, `live` for
   demo data that the admin app shows).
3. Move the business clock when a time-based rule needs exercising.
4. Test by hand or through the handset.
5. Roll back to the restore point. This also reverts changes made by hand.

The harness is documented for removal (`SIMULATION-HARNESS-REMOVAL.md`) because
it must not exist in a production deployment.

### 5.8 Setting up a machine

Done three times (Aug 27, Oct 6, Oct 13 for the web repo). The pattern: let the
agent do the setup and narrate it, then have it write the onboarding document
from what it actually did. Windows scripts were ported to macOS only after
checking they were still in use. Machine-specific traps are kept in agent
memory (`macos-setup-gotchas`).

### 5.9 Keeping the web app in step

The member web app is a separate repository that treats this one as the source
of truth. When one side changes a rule, the session writes a prompt for the
other repository (parcel limits, cancel rule, wording corrections) and it is
run there as its own task. Findings from web QA that belong here were collected
in a "findings to forward" document and worked through as a plan (5.4).

---

## 6. Verification ladder

Each change is verified at the lowest layer that can actually prove it, and
the report says which layers were and were not exercised.

| Layer | Command or tool | Proves |
|---|---|---|
| Static | `npm run build`, `flutter analyze` | Types, lints |
| Unit | `npm test -- --runInBand`, `flutter test --dart-define=API_BASE_URL=...` | Service logic, widget states, overflow sweep |
| Postgres integration | `npm run test:pg` (pg-specs) | Real SQL, column mapping, token revocation. Memory mode cannot prove these |
| API end-to-end | `npm run test:e2e` | HTTP contracts |
| Drift checks | `npm run access-drift` in `qa/`, copy guard | Route/role matrix and wording rules still match the code |
| Algorithm QA | `qa/python` (pytest) | Clustering and routing quality |
| Objective suite | `qa/` against staging (`QA_BASE_URL` to point elsewhere) | The ten research objectives, with CSV evidence |
| Device | ADB on the A51, Maestro flows in `flows/` | What a user sees; the only proof for layout and navigation defects |
| Post-deploy | `curl` against staging, `/download` page | The fix is live |

CI (`ci.yml`) runs on every PR and on `main`: backend type-check and unit
tests, Postgres integration, end-to-end, access-control drift, clustering and
routing QA, and mobile analyze. The mobile job is `continue-on-error` and does
not run `flutter test`, so widget tests are a local step only.

Rules learned the hard way:

- Compare against a baseline. "9 failing, identical to before my change" is a
  valid result; "some tests fail" is not.
- A test must be shown to fail without the fix.
- Never work around a check that is doing its job. Update the matrix, do not
  skip the job.
- Shared staging accounts have other writers (a real handset). Tests must not
  assume "the last row is mine".

---

## 7. Prompt templates

Each template below is also saved as its own file under
[prompts/](prompts/README.md), ready to copy. The files are the maintained
copies; 7.1 there carries the full rule text that is shortened here.

### 7.1 Investigate, then hand off

The most reused prompt in the project (about 20 sessions since 2026-10-03). It
was derived on 2026-09-11 by asking a session that had gone well to turn itself
into a template, then trimmed twice for token cost.

```
# ROLE
Investigate, then write an implementation prompt for a different agent. You do
not implement anything and you do not edit any file. Ask me for implementation
preferences.

Stop investigating once you can name the cause and the files to change. Don't
map the codebase. Don't run the full test suite.

# INPUT
DEFECT - what I saw, where, what I expected. Error text verbatim:
<paste the note, test case, log or screenshots>

# INVESTIGATE
- Confirm the behavior. Capture status codes and error strings verbatim.
- Find the cause, or what already exists to extend. Say if it's half-built.
- Identify the direct consumers of what you'd change, with file:line. If it
  touches a state machine, status table, permission matrix, or generated file,
  find everything that reads it.
- Note any check, drift test, or generated artifact that will fail, and the
  correct response to it.
- Find this area's verify command from the repo.
- Flag anything I said that's wrong.

# OUTPUT
Emit exactly one fenced block containing the implementation prompt, then stop.
Nothing after it except one line: its character count, and the single thing I
should sanity-check before handing it off.

Rules for that prompt:
- Under 32000 characters, hard limit. Aim for 3000.
- It stands alone. A cold agent with the repo and no access to this
  conversation must be able to execute it.
- Point, don't paste: backend/src/x.ts:251, not the function body.
- Repo-relative paths, verbatim error strings, no invented paths.

It must contain, in this order:
1. What's wrong / what to build - one paragraph, impact first.
2. Observed behavior, verbatim: exact commands, status codes, error strings.
3. Cause, stated as a conclusion, with file:line.
4. What to change, then an explicit out-of-scope list.
5. Decisions - made ones and why; open ones with options and a recommendation.
6. Consumers that must not break, with file:line.
7. Checks that will fail, and the correct response to each.
8. Tests to add: spec file, case names, the invariant each protects. Each new
   test must be shown to fail without the fix.
9. Verify: the exact commands, in order.
10. UNVERIFIED: anything not confirmed by reading or running.
11. The closing block below, verbatim.

# DON'T
No code beyond a one-line sketch. No paraphrased errors. No padding.
```

Closing block carried by every implementation prompt:

```
Follow the working rules in AGENTS.md. Express new rules as named predicates
with a comment explaining the reasoning, not inline conditions. Re-run
`git status` before starting; any tree state described above may be stale. Do
not revert, stash, or bundle anyone else's uncommitted work. Finish the whole
scope, or say exactly what you left and why. Then commit and push to its own
branch named <feature|fix>/<area>, containing only this task's changes - if
unrelated work is interleaved in the same files, isolate yours in a scratch
worktree rather than bundling it. Re-run the verification above on that clean
branch before pushing, and leave my working tree as you found it. No PR unless
I ask. Report what you verified and how, what you did not do and why,
pre-existing problems you left alone, and whether any lint errors are yours or
were already there.
```

### 7.2 Defect brief (direct implementation)

The shape of the September briefs, each of which became one branch and one PR:

```
<One-sentence statement of the defect, impact first.>

Reproduced against <environment> on <date>: <exact request, exact response,
counts>.

Root cause is in <file:line>: <short quote or description>.
<Where the correct rule already exists in the codebase, if it does.>

Impact: <who is hurt and how>.

What to do:
1. <change>
2. <decision to make deliberately, and write into a comment>
3. <tests: which spec, which cases>

Verify with: <exact command>. Baseline: <known pre-existing failures>.
```

### 7.3 Wave of fixes

```
Open <plan document>. Read <wave N> of the fixes needed and think of the best
way to fix them. Fully read the relevant files and the logic around them. Plan,
then implement. You may use background agents in parallel. If any fix needs an
action from me, tell me first.
```

Follow-up, always: `verify if the fixes made actually addressed the problems`.

### 7.4 Orchestration

```
Go through <plan file>. Orchestrate the implementation of its line items.
Check the latest version of the codebase first (local vs remote).
Workers: <Codex CLI for implementation / Claude subagents for checks>.
Hold worker output to a strict standard: verify each result against the plan,
not its report. Monitor workers and correct any that stall or drift.
Refine my requirements and ask me when a decision is mine.
```

### 7.5 Release

```
Trigger a new release from current main. List the changes since the last
version. -> (agent prepares the bump PR) -> "Yes, merge and tag"
```

### 7.6 "Deeper, not bigger"

Used for open-ended design and documentation tasks: before starting, the agent
states what a top professional would do with the task, then does that version
at the same scope instead of widening it.

---

## 8. How knowledge is kept

| Store | Holds | Updated |
|---|---|---|
| `AGENTS.md` | Current state, constraints, commands, role-routing contract | After each structural change |
| `docs/architecture/` | One document per shipped subsystem | With the feature PR |
| `docs/planning/`, `docs/design/` | Plans for multi-session work, including what is left | During the work, so another session can pick it up |
| `docs/assessment/` | Audits and fix plans | When an audit is run |
| `docs/testing/`, `qa/` | Test maps, test cases, evidence CSVs | With QA work |
| `docs/tutorials/` | How to operate things (harness, GitHub) | When the tool changes |
| Agent memory | Traps and decisions that are not in the code: release gotchas, handset workflow, shared-account hazards, standing preferences | When a session loses time to something |
| PR descriptions | What changed, test notes, known gaps (template) | Every PR |

The handoff habit: any session that may be cut off (usage limits, context
compaction, quitting the app) leaves a written plan or handoff prompt. Phrases
that recur: "safely pause this session", "document the work still needed".

---

## 9. Recurring friction and the guardrail for each

| Seen | Times | Guardrail |
|---|---|---|
| Uncommitted work from other sessions in the main checkout, swept into or blocking a commit | Often (Sep-Nov) | One worktree per task; "only this session's changes"; `git status` before starting |
| Agent reported "cannot verify on device" when it could | 3+ | Handset workflow in memory; the agent drives ADB itself and asks only for unlock/plug-in |
| Agent claimed done without checking the deployed result (missing images on `/download`, version not bumped) | 3 | Post-deploy check against the live URL is part of done |
| CI red on `main` after a feature PR (access matrix, Flutter version, Prophet in CI) | 5+ | Drift job; pinned Flutter; auto-fix on every PR |
| Stacked PRs merged out of order, PR left targeting a deleted branch | 2 | Ask for the merge order; prefer independent PRs into `main` |
| Subagents stalled unnoticed | 3 | Lead monitors and corrects (standing rule) |
| Usage limit hit mid-orchestration | 6 | Fewer parallel agents; stop point plus handoff prompt |
| Railway did not deploy the latest `main` | 3 | Deploy workflow is path-filtered; trigger manually with `workflow_dispatch` |
| Secrets expiring or lost (download token, Railway token, keystore) | 4 | Inventory in memory; pre-date readiness check (done 2026-11-03) |
| Tests that depend on today's date or on shared staging state | 3 | Assert on deltas; never assume sole writer |

One item needs action rather than a guardrail: on 2026-09-07 the staging
database URL, including its password, was pasted into a session and is stored
in that transcript in plain text. Rotate that password if it has not been
rotated since.

---

## 10. What would make this fully repeatable

Ordered by how much round-trip time each would have saved in the sessions.

1. **Use the saved templates.** 7.1 to 7.6 were re-pasted from chat history
   about 20 times. They now live under `docs/workflow/prompts/`; turning them
   into slash commands would remove the copy step as well.
2. **Make worktree-per-task the default**, including for the main checkout.
   The single most frequent source of confusion was a shared dirty tree.
3. **Write a definition of done per change type** (backend-only, mobile UI,
   release) that names the required verification layers from section 6,
   including the post-deploy check.
4. **Add route changes to the PR template**: "new or changed routes are in the
   access matrix". It has broken `main` repeatedly.
5. **Make mobile CI blocking.** The mobile job only analyzes and cannot fail a
   PR. A task to add `flutter test` was briefed on 2026-10-03 and is not in
   `ci.yml` today.
6. **Keep an intake log.** Tester findings arrive as chat notes, spreadsheets
   and PDFs and are tracked only inside sessions. GitHub Issues were used in 2
   of 125 sessions. One list with an id per finding would connect a finding to
   its branch, PR and release.
7. **Script the release.** The bump, PR, merge, tag and page check are the same
   every time and were done by hand 23 times.
8. **Separate staging from production** before real customers depend on it.
   Today testers, demos, QA automation and users share one environment and one
   database.
9. **Retire the stale documents** (`DEV-TEST-DEPLOY-WORKFLOW.md`, `HANDOFF.md`,
   `TUTORIAL-SEED-SANDBOX.md`) or mark them historical, so agents do not act
   on them.
