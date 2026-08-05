# 04 — The Roadmap: Four Phases from Laptop to Play Store

Total realistic timeline: **7–10 weeks**. The long pole is not the technology —
it's Google's mandatory 14-day closed test plus tester wrangling. Everything
technical is parallelizable with it.

```
Week:        1   2   3   4   5   6   7   8   9   10
Phase 0     ██
Phase 1         ██████████
Phase 2                     ██████████████
Phase 3                                     ██████
                    ▲ Play account +        ▲ Public
                      testers recruited       launch
```

---

## Phase 0 — Foundations (Week 1)

**Goal:** every account exists, every blocker with a waiting period is started.

- Work through the checklist in [03-accounts-and-costs.md](03-accounts-and-costs.md).
- Submit Play Console identity verification (days of waiting — start now).
- Start recruiting your 12+ DCPH testers now. People are slower than servers.
- Give the coding agent access to the repo and the two Google Cloud projects.

**Done when:** you can log into Cloud Console, Firebase, and Play Console; the
budget alarm is set; testers are lined up.

## Phase 1 — Build the new home (Weeks 2–4)

**Goal:** the backend runs on Google Cloud (staging), fully off Supabase.

The coding agent executes docs `01`–`04` of the agent set:

- Package the backend into a container (with the Python ML runtime inside).
- Stand up staging infrastructure: Cloud Run, Cloud SQL, Storage, secrets.
- Replace the four Supabase pieces (database, auth, storage, realtime) — the
  app was deliberately built with a swappable data layer, so this is
  systematic work, not a rewrite.
- Wire the deploy robots: merge to `main` → staging updates itself.
- Point a **staging build** of the mobile app at the cloud backend.

**Your role:** approvals, and clicking through the app against staging like a
real member/rider/admin. If something feels broken, it goes on the list.

**Done when:** the *entire end-to-end flow* (register → approve → book → batch →
route → deliver → POD → rate) works on a phone talking only to Google Cloud,
with Supabase turned off.

## Phase 2 — Closed testing (Weeks 4–7) ← the mandatory 14 days lives here

**Goal:** production environment live; real DCPH testers using the real app.

- Agent stands up the **production** project (same shape as staging) and runs
  the data/user migration if you have accounts worth keeping.
- First signed **AAB** uploaded to the Play Console **closed testing track**.
- Store listing drafted: name, descriptions, screenshots, privacy policy,
  Data Safety form, content rating (details in
  [05-play-store-guide.md](05-play-store-guide.md)).
- Your 12+ testers install via the Play Store link and **stay opted in for 14
  consecutive days** — this is a Google rule, not a suggestion. Testers who
  drop out and rejoin reset their own clock. Recruit 15–18 so dropouts don't
  hurt you. Push fixes as updates during the window (updates don't reset it).

**Your role:** herd the testers (a group chat helps), collect complaints,
prioritize fixes with the agent, keep everyone opted in.

**Done when:** 14 clean days have passed, crashes are at zero or near it, and
the Play Console shows you're eligible to apply for production.

## Phase 3 — Launch (Weeks 7–10)

**Goal:** anyone can find and install Renier Express on the Play Store.

- Apply for **production access** in the Play Console (you'll answer questions
  about your testing; Google reviews it — typically days, up to ~2 weeks).
- Final review of the store listing; agent does the production go-live runbook
  (backups verified, alerts on, rollback tested).
- Release with a **staged rollout** (e.g. 20% of users first, then 100%) — a
  standard safety valve.
- First app review by Google: usually 1–7 days for a new app.

**Done when:** the app is public, monitoring is green, and you've moved to the
routines in [06-running-your-app.md](06-running-your-app.md).

---

## The go/no-go gates (don't skip these)

| Gate | Before moving to… | The question |
|---|---|---|
| G1 | Phase 2 | Does the full flow work on staging with Supabase fully off? |
| G2 | Phase 2 launch | Backups tested? Can we restore the database from scratch? |
| G3 | Phase 3 | 14-day test complete, crash-free rate >99%, testers can do their real jobs in the app? |
| G4 | Public | Privacy policy live, Data Safety form accurate, support email works? |

## Risks worth knowing in advance

- **Play identity verification stalls** → started in Phase 0 precisely for this.
- **Testers drop out mid-window** → over-recruit; the 14 days are per-tester.
- **The ML training dataset isn't ready** → fine. The system launches in
  rule-based mode by design (your paper's Phase-1 gating) and models activate
  later via the import + retrain endpoints. Not a launch blocker.
- **Google review rejection** → most common causes for an app like yours:
  missing privacy policy, Data Safety form not matching actual permissions
  (yours: location + camera), or login screens the reviewer can't get past —
  the plan includes providing Google a dedicated reviewer account.
