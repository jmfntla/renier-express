# Sprint 1 Plan: Renier Express Development Kickoff

## Summary
This sprint starts from a docs-only project and aims to create the first working engineering baseline for Renier Express in a `10 working day`, `solo lead-first` setup. The sprint should not try to finish the full Capstone MVP. It should establish the actual repo, shared architecture, database foundation, API contracts, and one end-to-end thin slice that proves the platform can support the documented workflow.

Primary sprint outcome:
- Running monorepo with `backend/` and `mobile/` scaffolds
- Supabase schema and env templates in place
- Auth, member approval, booking, batching, route optimization, status, and POD APIs implemented at minimum viable depth
- Flutter app scaffold with role-based routing and core screens connected to real or stubbed APIs
- Python DBSCAN and OR-Tools integration proven with sample data
- One demo flow working: `register -> approve -> create booking -> generate batch -> optimize route -> rider updates stop -> POD -> delivered`

Important public interfaces to lock in during this sprint:
- Initial NestJS REST contracts for `auth`, `users/admin verification`, `bookings`, `admin batches`, `routes`, `status`, `pod`, `ai/capacity`, and `admin/ai/status`
- Supabase schema for `profiles`, `addresses`, `invite_links`, `rider_profiles`, `orders`, `order_status_history`, `stops`, `batches`, `proof_of_delivery`, `rider_locations`, `notifications`, `device_tokens`, `system_config`, and `ai_training_data`
- Flutter role-based navigation contract driven by `profiles.role` and `profiles.registration_status`

## Sprint Schedule
### Day 1: Repo and environment baseline
- Create the actual repo structure from the dev environment guide: root files, `backend/`, `mobile/`, `backend/python/`, `.gitignore`, `.editorconfig`, `.env.example`
- Initialize NestJS, Flutter, and Python dependency baselines exactly as documented
- Add README with local startup steps and expected service ownership
- Define branch naming, PR checklist, and “API-first” workflow in repo docs

Acceptance for Day 1:
- Both apps scaffold cleanly
- Backend starts
- Flutter app launches to a placeholder shell
- Environment templates cover Supabase, Maps, Firebase, Cloudinary, app URL, and hub coordinates

### Day 2: Database and backend skeleton
- Create Supabase SQL for enums, core tables, indexes, and seed `system_config`
- Implement backend module skeletons and shared infrastructure: config, Supabase service, auth guard, roles guard, base DTOs, exception/filter layer, reference code utility, hub assignment utility
- Add Swagger or equivalent API contract visibility for all Sprint 1 endpoints

Acceptance for Day 2:
- Schema can be applied without manual edits
- Backend module structure matches the technical specification
- Protected and role-based routes can be declared consistently

### Day 3: Auth and user verification slice
- Implement `POST /auth/register`, `POST /auth/login`, `POST /auth/register/invite/:token`
- Implement admin verification endpoints and pending-member query
- Add Cloudinary upload handling for DCPH ID image if present
- Build Flutter auth flow shell: login, registration, pending approval, role redirect after login
- Keep invite generation and deep-link polish stubbed if needed, but preserve endpoint contract

Acceptance for Day 3:
- New member can register and land in pending state
- Admin can approve a member
- Approved member can sign in and route into member home
- Rejected/pending routing rules are enforced

### Day 4: Booking and address foundation
- Implement address CRUD and booking creation/list/detail/cancel endpoints
- Enforce booking validation rules from the spec: approved member only, pickup date >= tomorrow, delivery date >= pickup date, capacity check, hub assignment, reference code generation, two-stop creation, status history entry
- Implement `GET /ai/capacity/:date` as Phase 1 rule-based logic
- Build Flutter member screens for create booking, booking list, and booking detail with API integration
- Use typed mock fallback only where external services are not yet available

Acceptance for Day 4:
- Approved member can create a booking
- Booking writes `orders`, two `stops`, and `order_status_history`
- Capacity endpoint drives date availability
- Member can see created orders in-app

### Day 5: Batch generation and admin review
- Implement Python `cluster.py` plus NestJS batch service integration through subprocess execution
- Implement `POST /admin/batches/generate`, `GET /admin/batches`, `GET /admin/batches/:id`, and batch update endpoint for rider assignment/confirmation
- Handle hub-separated clustering, cluster creation, stop assignment, and unassigned noise stops
- Build Flutter admin screens for pending members and batch overview/detail

Acceptance for Day 5:
- Admin can generate batches for a target date from confirmed stops
- Noise stops are visible separately
- Suggested rider assignment field exists, even if coverage-zone matching is initially basic
- Admin can confirm a batch for route generation

### Day 6: Route optimization and rider route consumption
- Implement Python `optimize.py` with a minimal OR-Tools route solver path
- Add route optimization endpoint and rider “today route” endpoint
- If Google route matrix is not yet ready, use a temporary haversine-based matrix behind the same service boundary so the interface stays stable
- Build Flutter rider home and daily route screens with ordered stops and local caching hook points

Acceptance for Day 6:
- Confirmed batch can be optimized into ordered stop sequence
- Rider can fetch today’s route
- Route starts and ends at hub and assigns `route_sequence_index`

### Day 7: Status state machine and rider execution flow
- Implement `PATCH /orders/:id/status` with the documented 13-state transition rules
- Persist status history, failed-attempt count, reschedule behavior, and guardrails around invalid transitions
- Build rider stop detail and failed-attempt UI
- Wire pickup and basic delivery state updates from Flutter

Acceptance for Day 7:
- Valid transitions succeed and invalid ones fail with clear errors
- Failed attempt increments persist across reschedules
- Rider can progress stops through pickup/in-transit/out-for-delivery/failed-attempt flows

### Day 8: POD, uploads, and delivered completion
- Implement upload proxy if needed and `POST /orders/:id/pod`
- Store POD photo/signature metadata, payment status, capture coordinates, and transition to `delivered`
- Build Flutter POD screen with photo, signature, remarks, and paid/unpaid input
- Add minimal rider earnings aggregation endpoint if time permits; otherwise stub it with stable contract

Acceptance for Day 8:
- Order cannot reach `delivered` without a POD row
- Rider can complete delivery from the app
- Member booking detail reflects delivered state and POD summary data

### Day 9: Notifications, AI placeholder status, and hardening
- Implement in-app notifications table write path for core events; FCM send path can be best-effort if credentials are not ready
- Implement `GET /admin/ai/status` placeholder endpoint
- Add basic admin dashboard aggregation if capacity allows; otherwise return minimal counters with stable response shape
- Tighten RLS scripts and backend service-role usage notes
- Add seed/dev fixtures for demo accounts and sample orders

Acceptance for Day 9:
- Core events create notification records
- AI placeholder endpoints return Phase 1 values
- Demo data can be loaded for walkthroughs

### Day 10: End-to-end validation and sprint closeout
- Run the full manual demo script across admin, member, and rider roles
- Fix blocking bugs only
- Document setup, known gaps, and next-sprint priorities
- Record API contract gaps and external-service blockers that still need production credentials

Acceptance for Day 10:
- Demo flow works from registration through POD delivery
- Core services start from a clean checkout using the documented environment
- Remaining Capstone MVP items are clearly separated into next sprint work

## Test Plan
- Backend unit tests:
  - Booking validation rules
  - Reference code generation
  - Hub assignment utility
  - Status state machine with all valid and invalid transitions
  - Batch service parser for DBSCAN subprocess output
  - Route service parser for OR-Tools subprocess output
- Backend integration tests:
  - Register -> approve -> login
  - Create booking -> creates order + two stops + confirmed status
  - Generate batches -> creates batch records and assigns stops
  - Optimize route -> assigns sequence
  - Submit POD -> creates `proof_of_delivery` and marks delivered
- Flutter/manual tests:
  - Pending member cannot book
  - Approved member can book and see status updates
  - Admin can approve members and manage batches
  - Rider can view route, mark failed attempt, and submit POD
- Demo scenarios:
  - Happy path: registration to delivery completion
  - Failure path: failed attempt then reschedule
  - Capacity path: unavailable date blocked by Phase 1 capacity logic

## Assumptions and Defaults
- This sprint starts from zero implementation. The current folder contains documentation only and is not yet an initialized Git repository.
- The sprint is the first development sprint, not the full Capstone MVP sprint. It is intentionally scoped to establish the MVP foundation plus one working thin slice.
- GPS live tracking, full FCM reliability, intraday insertion acceptance flow, analytics richness, invite-link UX polish, and rider earnings polish are not primary completion criteria for this sprint unless they fit after the thin slice is stable.
- AI remains gated in Phase 1. Only rule-based capacity and placeholder AI status/ETA behavior are implemented.
- External credentials may not all be available on Day 1. Stable contracts and local fallbacks are preferred over blocking on services.
- For route optimization, a fallback distance matrix implementation is acceptable in Sprint 1 as long as the service boundary is kept compatible with later Google Routes integration.
