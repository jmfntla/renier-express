# Handoff — Renier Express

**Last updated:** 2026-06-09

The active objective is a complete, production-ready application for real users. The current
roadmap for closing the remaining gaps lives in a dedicated document — **read it first.**

## 👉 Start here

**[`INDUSTRY-STANDARDS-GAP-ANALYSIS.md`](../assessment/INDUSTRY-STANDARDS-GAP-ANALYSIS.md)** — the single
source for current platform state and next work. It contains:

- §1–4 — feature inventory per role (member / rider / admin) vs. industry standard, with ✅/🟡/❌ status
- §5 — what the system already does well
- §6–7 — biggest gaps + tiered priority order
- §8 — quality critique of *existing* implementations (where the build is non-standard)
- §9 — **implementation guide**: how to build each item correctly (Data · Backend · Mobile · Done-when), with a dependency-aware build order
- Sources — the industry references the benchmark is based on

When picking up work, choose an item from §9 and follow its spec. The suggested
first items (per §9 build order) are: **B2** (settings/config store), **B1** (self-service
account endpoints), the **payout ledger** (§9.5), and **R6** (rider availability toggle).

## Supporting context (background, not the roadmap)

- `docs/planning/USER-READY-APPLICATION-PLAN.md` — product target and readiness criteria
- `docs/context/RenierExpress_Master_Context_v7.md`
- `docs/context/RenierExpress_Technical_Specification_v3.md`
- `docs/context/Renier_Express_Operational_Workflows_v3.md`
- `docs/design/screenshots/` — prototype screens; compare mobile UI against these

## Ground rules

- The codebase is the source of truth. Verify before trusting any doc.
- Keep API contracts stable unless a chosen §9 item requires a change.
- Preserve in-memory default behavior while extending Supabase-backed paths coherently.
  New tables/fields need both `*.repository.memory.ts` and `*.repository.supabase.ts`
  plus a patch under `backend/supabase/patches/`.
- Run the verification commands below after any meaningful change.

## Test accounts (in-memory mode)

- `admin@renierexpress.local` / `admin123`
- `rider@renierexpress.local` / `rider123`
- `member@renierexpress.local` / `member123`

## Verification commands

```
cd backend && npm run build
cd backend && npm test -- --runInBand <relevant.spec.ts>
cd mobile && flutter analyze
```

---

> Previous session-by-session implementation logs (Sessions 1–23) were removed
> to keep this handoff actionable. They are recoverable from git history if needed.
