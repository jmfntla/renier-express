# Maestro Flows

These flows are the first runnable slice of the Renier Express internal E2E harness.

What is implemented today:

- `auth-member-register.yaml`
- `auth-logout.yaml`
- `admin-approve-member.yaml`
- `admin-generate-batches.yaml`
- `admin-assign-batch-rider.yaml`
- `admin-suspend-member.yaml`
- `member-book-happy-path.yaml`
- `rider-progress-to-pod-ready.yaml`
- `rider-pod-capture-happy.yaml`
- `member-sees-delivered.yaml`
- `member-receives-delivery-notification.yaml`
- `_helpers/login.yaml`

These flows have no orchestrator at present: `run-e2e.ps1` was removed because the `db-assert.ts` helper it depended on no longer exists. Run a flow directly with `maestro test`. Together they cover the main golden path through actual app screens for:

- member approval
- batch generation
- batch assignment/confirmation
- rider status progression into POD readiness
- POD capture

The remaining Node helpers are now read-only assertions and context lookups, not hidden state transitions.

Recently added app support that these flows can lean on:

- persisted mobile sessions stored in the platform keystore
- suspended/rejected account handling screens
- notification deep-link routing from push payload data
- bulk `mark all read` notification action
- admin member reject/suspend/reactivate controls
- admin batch rider assignment controls
- test-mode same-day standard booking support for the E2E harness

## Running these

Maestro is **not installed on every machine** — check with `maestro --version`
before assuming a flow failure is a real one.

These flows select purely by `id:`, which resolves against the
`Semantics(identifier:)` values that `mobile/lib/config/test_keys.dart` sets. No
special build is needed; see
[docs/testing/DEVICE-AUTOMATION.md](../docs/testing/DEVICE-AUTOMATION.md).

Before a run, confirm the selectors still match the app:

```bash
cd qa && npm run key-drift
```

