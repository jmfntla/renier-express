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

The orchestrator in [run-e2e.ps1](/abs/e:/repo/renier-express/run-e2e.ps1:1) now drives the main golden path through actual app screens for:

- member approval
- batch generation
- batch assignment/confirmation
- rider status progression into POD readiness
- POD capture

The remaining Node helpers are now read-only assertions and context lookups, not hidden state transitions.

Recently added app support that these flows can lean on:

- persisted mobile sessions with Supabase token refresh hookup
- suspended/rejected account handling screens
- notification deep-link routing from push payload data
- bulk `mark all read` notification action
- admin member reject/suspend/reactivate controls
- admin batch rider assignment controls
- test-mode same-day standard booking support for the E2E harness
