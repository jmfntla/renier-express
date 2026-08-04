# Renier Express System Guide

This file explains:

1. how the frontend works
2. how the backend works
3. how the main algorithms work

The goal is to make the system easy to understand first, while still leaving a short technical summary at the end of each section.

## Big picture

Renier Express is a delivery platform with three user roles:

- `admin`: plans batches, assigns riders, reviews operations
- `member`: creates bookings and tracks deliveries
- `rider`: follows routes, updates statuses, and submits proof

The app works like this:

1. a user does something in the Flutter app
2. the app sends a request to the NestJS backend
3. the backend applies business rules
4. the backend saves data in either the in-memory store or Supabase
5. for routing, clustering, and AI, the backend may call Python scripts
6. the result comes back to the app and the UI updates

Technical summary: `mobile/` is the client, `backend/` is the API and orchestration layer, and `backend/python/` contains the heavier algorithm/model logic.

## How the frontend works

### App structure

The frontend lives in `mobile/` and is a Flutter app.

The easiest way to think about it is:

- `app.dart` decides where users should go
- providers hold session and realtime state
- services talk to the backend
- screens display role-specific flows

The app is organized by role instead of by generic pages. That means the admin, member, and rider each get their own shell and screens, which makes the code easier to match to the business workflow.

Technical summary: the frontend entry point is [app.dart](/E:/repo/renier-express/mobile/lib/app.dart), and the app is split into role-based screen folders under `mobile/lib/screens/`.

### Routing and navigation

Routing is handled in `mobile/lib/app.dart` using `GoRouter`.

The router checks the current session and decides where the user belongs:

- no session -> login
- suspended account -> suspended screen
- rejected account -> rejected screen
- pending member -> pending approval flow
- approved admin -> admin shell
- approved rider -> rider shell
- approved member -> member shell

There is also a member onboarding check, so newly approved members can be sent through onboarding before landing in the normal member home.

This is important because navigation is not just page-to-page. It is controlled by account role and account status.

Technical summary: `GoRouter` uses `sessionProvider` plus `onboardingSeenProvider` to redirect users to `/login`, `/admin`, `/member`, `/rider`, or account-status routes.

### Session and authentication state

The frontend session logic lives in `mobile/lib/providers/session_provider.dart`.

This provider is responsible for:

- logging in
- registering
- restoring a saved session
- logging out
- syncing with Supabase auth if refresh tokens exist
- registering device tokens for notifications

So even though the UI feels simple, there is a lot of session handling behind the scenes.

The app also supports both local/in-memory behavior and Supabase-backed behavior. That is why the session provider tries to attach a Supabase session when tokens are available, but still works even when local/in-memory mode is active.

Technical summary: `SessionNotifier` stores a `SessionUser`, persists it locally, refreshes route state through `routeRefreshStream`, and optionally binds to `Supabase.instance.client.auth`.

### Calling the backend

The frontend does not let screens call HTTP directly. It uses two layers:

- `ApiClient`
- `BackendRepository`

`ApiClient` is the low-level HTTP helper. It:

- sends requests with Dio
- tries multiple local base URLs
- adds bearer tokens
- reports friendly API errors

`BackendRepository` is the app-friendly wrapper. It:

- exposes methods like `createBooking`, `generateBatches`, and `submitPod`
- converts JSON into typed models
- caches responses
- invalidates cache when data changes

This makes the screens simpler, because they mostly ask the repository for data and render the result.

Technical summary: [api_client.dart](/E:/repo/renier-express/mobile/lib/services/api_client.dart) handles transport and retries across candidate base URLs, while [backend_repository.dart](/E:/repo/renier-express/mobile/lib/services/backend_repository.dart) is the main frontend data-access facade.

### Realtime updates

The app also listens for Supabase Realtime events through `mobile/lib/providers/realtime_providers.dart`.

These subscriptions watch tables like:

- `orders`
- `stops`
- `batches`
- `notifications`
- `proof_of_delivery`
- `proof_of_pickup`
- `rider_locations`

The app does not fully rebuild everything from each event payload. Instead, it treats realtime changes as a signal that something changed and then refreshes the relevant data.

That keeps the realtime layer simple and practical.

Technical summary: the realtime providers subscribe to `onPostgresChanges` per table and emit lightweight refresh events rather than full state diffs.

## How the backend works

### Backend structure

The backend lives in `backend/` and is built with NestJS.

Its job is to:

- receive API requests
- validate them
- run business rules
- read and write data
- call Python scripts when advanced processing is needed

The backend is split into feature modules like:

- auth
- booking
- batch
- route
- status
- pod
- notification
- ai
- gps

That means each main business area has its own controller and service.

Technical summary: [app.module.ts](/E:/repo/renier-express/backend/src/app.module.ts) wires together feature modules, while `main.ts` applies global validation, filters, interceptors, CORS, and Swagger.

### Request flow

A normal backend request flows like this:

1. controller receives the HTTP request
2. DTO validation checks the input
3. a service applies the business logic
4. repositories save or load data
5. the response is returned in a consistent format

This is the core pattern across the backend. Controllers stay thin, and services do most of the real work.

Technical summary: NestJS uses global `ValidationPipe`, a global exception filter, and a response transform interceptor defined in [main.ts](/E:/repo/renier-express/backend/src/main.ts).

### Persistence layer

The backend was built so that business logic does not depend directly on one storage engine.

Instead, services use repository interfaces such as:

- `OrderRepository`
- `StopRepository`
- `BatchRepository`
- `ProfileRepository`

Each repository can be backed by either:

- the in-memory `AppStore`
- Supabase

This is useful because the system can still run in local/in-memory mode, while also supporting the real database path.

Technical summary: [repositories.module.ts](/E:/repo/renier-express/backend/src/repositories/repositories.module.ts) chooses memory or Supabase implementations through the persistence mode resolver.

### Authentication behavior

The auth system supports two modes.

In memory mode:

- users are checked against stored local profiles
- session tokens come from the in-memory session table

In Supabase mode:

- auth users are created in Supabase Auth
- login uses Supabase `signInWithPassword`
- the backend returns Supabase access and refresh tokens

Registration also has two paths:

- regular member registration -> pending approval
- invite-code registration -> auto-approved member

So auth is tied closely to the member approval workflow, not just login.

Technical summary: [auth.service.ts](/E:/repo/renier-express/backend/src/modules/auth/auth.service.ts) branches between memory and Supabase auth, and it also handles invite validation, admin notification, and registration status assignment.

## Main backend workflows

### Booking creation

Booking creation is handled by `BookingService`.

When a member creates a booking, the backend:

1. checks that the member is approved and active
2. validates pickup and delivery dates
3. checks delivery-day capacity
4. assigns the nearest hub
5. calculates payment-on-delivery values
6. creates the order
7. creates a pickup stop
8. creates a delivery stop
9. moves the order into `confirmed`
10. stores training data and sends notifications

The important design idea here is that the system creates both the order and the stops right away. That is what makes later batching and routing possible.

Technical summary: [booking.service.ts](/E:/repo/renier-express/backend/src/modules/booking/booking.service.ts) creates `orders`, `stops`, status history, and AI training rows, then notifies admins and the member.

### Batch generation

Batch generation is handled by `BatchService`.

Its job is to turn many unbatched stops into workable rider batches for a selected date.

In simple terms, it:

1. gathers stops for the date
2. separates them by hub
3. groups nearby stops together
4. keeps same-day pickup and delivery relationships valid
5. assigns clusters to riders
6. creates draft batches
7. seeds a draft route order for preview

This is not only about grouping by distance. It also has to respect real delivery constraints like rider coverage and pickup-before-delivery logic.

Technical summary: [batch.service.ts](/E:/repo/renier-express/backend/src/modules/batch/batch.service.ts) orchestrates clustering, same-day order preservation, rider-fit scoring, draft batch creation, stop assignment, and draft route seeding.

### Route optimization

Route optimization is handled by `RouteService`.

Its job is to decide the order in which a rider should visit the stops in a batch.

The route service:

1. loads the batch stops
2. builds a hub depot
3. builds pickup-before-delivery precedence rules
4. asks the Python optimizer for the best order
5. falls back to a JavaScript optimizer if Python is unavailable
6. writes the final stop sequence back to the database
7. stores route distance and time estimates

This makes route optimization a separate step from batch generation. First the system decides which stops belong together, then it decides the best order to visit them.

Technical summary: [route.service.ts](/E:/repo/renier-express/backend/src/modules/route/route.service.ts) calls `backend/python/optimize.py`, normalizes the result, enforces precedence again, updates `routeSequenceIndex`, and stores route metrics.

## How the algorithms work

### Hub assignment algorithm

The hub assignment logic is very simple and very important.

For each booking, the system compares the dropoff location to the configured Bulacan hub and Makati hub. It calculates which hub is closer and assigns that hub to the order and its stops.

This matters because hub assignment decides which operational pool the stop belongs to before batching even starts.

Technical summary: [hub-assignment.ts](/E:/repo/renier-express/backend/src/common/utils/hub-assignment.ts) uses haversine distance and returns either `bulacan` or `makati`.

### Clustering algorithm for batches

The clustering logic is centered on DBSCAN in `backend/python/cluster.py`.

The basic idea is:

- stops that are geographically close should usually be batched together
- isolated outliers should not automatically destroy the grouping
- very large groups should be split
- very tiny groups should not stay tiny if they can be absorbed sensibly

The script does this in stages:

1. normalize stop coordinates
2. build a distance matrix
3. compute an adaptive epsilon radius
4. run DBSCAN
5. separate clusters from noise
6. move noise points into the nearest good cluster when possible
7. split oversized clusters
8. merge or split again if the caller wants a target number of batches

This works well for delivery operations because real stop patterns are not neat circles or fixed-size groups.

Technical summary: [cluster.py](/E:/repo/renier-express/backend/python/cluster.py) uses haversine distance, a precomputed DBSCAN matrix, adaptive epsilon, noise reassignment, and target-batch convergence logic.

### Same-day pickup and delivery rule

A pure geographic cluster is not enough for real deliveries.

If an order has both pickup and delivery on the same day, the system must avoid creating a situation where the rider is scheduled to deliver something before collecting it.

So after geographic clustering, the backend applies extra business rules to keep same-day pickup and delivery behavior operationally valid.

This is one of the best examples of how business rules sit on top of raw algorithm output.

Technical summary: [batch.service.ts](/E:/repo/renier-express/backend/src/modules/batch/batch.service.ts) coalesces and balances clusters while preserving same-day pickup/delivery relationships.

### Rider assignment algorithm

Once stops are clustered, the system still needs to decide which rider should take which cluster.

The backend looks at rider coverage zones and converts them into broad area buckets such as:

- Bulacan
- North Metro
- Central Metro
- Makati/BGC
- South Metro

Then it prefers riders whose coverage makes sense for the hub and area of the cluster. It also considers current rider load so one rider does not receive everything.

So the assignment is not random and not purely equal-share. It tries to balance geography and workload at the same time.

Technical summary: [batch.service.ts](/E:/repo/renier-express/backend/src/modules/batch/batch.service.ts) infers rider area buckets, scores rider-hub fit, tracks existing load, and packs clusters into draft rider batches.

### Route optimization algorithm

The Python route optimizer in `backend/python/optimize.py` uses OR-Tools.

In plain language, it:

1. treats the hub as the starting point
2. treats all batch stops as route points
3. calculates travel costs between every pair of points
4. applies pickup-before-delivery rules
5. searches for a good stop order

It then returns:

- ordered stop IDs
- total route distance
- estimated route duration

This gives the backend a practical route sequence for the rider.

Technical summary: [optimize.py](/E:/repo/renier-express/backend/python/optimize.py) builds a one-vehicle routing model with OR-Tools, uses `PATH_CHEAPEST_ARC` plus `GUIDED_LOCAL_SEARCH`, and enforces pickup-delivery precedence through a distance dimension.

### Route fallback algorithm

If Python or OR-Tools is unavailable, the backend still needs a route.

So the TypeScript fallback route logic:

1. starts at the hub
2. repeatedly picks the nearest valid next stop
3. blocks deliveries until their pickup has happened
4. tries to improve the route by reversing route segments

This is simpler than OR-Tools, but it keeps the system functional and still respects the most important rule: do not deliver before pickup.

Technical summary: [route.service.ts](/E:/repo/renier-express/backend/src/modules/route/route.service.ts) includes a nearest-feasible-stop fallback plus a local segment-reversal improvement pass with precedence checks.

### Capacity algorithm

Capacity checking is currently rule-based, not machine-learned.

The logic is:

1. read the configured daily capacity limit
2. count how many orders already exist for the delivery date
3. return total, used, and remaining capacity

That makes capacity easy to understand and easy to enforce during booking creation.

Technical summary: [ai.service.ts](/E:/repo/renier-express/backend/src/modules/ai/ai.service.ts) reads `daily_capacity_limit` from system config and compares it to `orders.countForDeliveryDate(date)`.

### ETA prediction algorithm

ETA prediction supports two modes.

If the XGBoost model is not enabled, the backend returns a default rule-based estimate.

If the model is enabled, the backend sends a feature set to `backend/python/estimate.py`, where XGBoost predicts delivery duration.

The current feature inputs include:

- distance
- day of week
- hour of day
- area cluster
- batch size
- stop sequence position

This means the ETA feature is already real enough to train and predict, but it is still growing and not yet the most mature part of the system.

Technical summary: [estimate.py](/E:/repo/renier-express/backend/python/estimate.py) trains an `XGBRegressor` on rows with `actualDeliveryDurationMinutes` and saves a `joblib` model for inference.

### Booking forecast algorithm

Booking forecasting uses Prophet in `backend/python/forecast.py`.

The purpose is to estimate how many bookings may happen over the next several days.

The training flow is:

1. group training rows by booking date
2. build a time-series dataset
3. train a Prophet model with weekly seasonality
4. save the model

The prediction flow is:

1. load the saved model
2. generate the next 14 days
3. return the predicted booking range for each day

This is mainly useful for planning and AI readiness rather than for enforcing immediate booking decisions.

Technical summary: [forecast.py](/E:/repo/renier-express/backend/python/forecast.py) trains a Prophet model from daily booking counts and returns 14-day forecasts with lower and upper bounds.

## Why the architecture is set up this way

### Orders and stops are separate

One of the most important design choices in this project is that an order is not the same thing as a stop.

- an order is the customer-level business record
- a stop is the operational action a rider must perform

This separation is what makes batching, route ordering, pickup proof, and proof of delivery much easier to model correctly.

Technical summary: the domain model separates customer intent (`orders`) from execution units (`stops`), which the batch and route services operate on directly.

### Services own workflows

The backend is easier to maintain because services own the real workflows.

For example:

- `BookingService` owns booking creation rules
- `BatchService` owns draft batch generation
- `RouteService` owns route ordering

That means the logic is not scattered across controllers or tied too closely to the database layer.

Technical summary: feature services are the primary business-rule boundary, while controllers stay thin and repositories isolate persistence details.

### Python is used where it helps most

NestJS is good at API structure and application workflows.
Python is good at scientific libraries, optimization, and ML tools.

So the project uses:

- NestJS for orchestration and API contracts
- Python for clustering, route solving, and AI model scripts

This split is practical and matches the strengths of both ecosystems.

Technical summary: NestJS launches Python subprocesses for DBSCAN, OR-Tools, XGBoost, and Prophet tasks, then translates results back into application records.

## Quick end-to-end examples

### Member creates a booking

The frontend collects booking data and sends it to the backend. The backend validates the member, checks dates and capacity, assigns a hub, creates the order and two stops, then confirms the booking and sends notifications.

Technical summary: `CreateBookingScreen` -> `BackendRepository.createBooking()` -> `/bookings` -> `BookingService.createBooking()` -> repositories -> response.

### Admin generates batches

The frontend asks the backend to generate batches for a date. The backend gathers eligible stops, clusters them, assigns riders, creates draft batches, and seeds route previews.

Technical summary: admin flow -> `/admin/batches/generate` -> `BatchService.generate()` -> `cluster.py` -> draft batches + seeded route sequence.

### Admin optimizes a route

The frontend asks to optimize a specific batch. The backend loads the stops, solves the route order, saves the stop sequence, and stores route metrics.

Technical summary: admin flow -> `/admin/routes/optimize/:batchId` -> `RouteService.optimize()` -> `optimize.py` or TS fallback -> updated batch/stop route data.

## Final takeaway

The easiest way to understand Renier Express is this:

- the frontend is role-based and workflow-driven
- the backend is service-based and rule-driven
- orders become stops
- stops become batches
- batches become routes
- Python helps with the heavy math and model work

If you keep that chain in mind, most of the repository becomes much easier to follow.

Technical summary: the system is a Flutter client over a NestJS domain layer with repository-based persistence and Python-assisted operational algorithms.
