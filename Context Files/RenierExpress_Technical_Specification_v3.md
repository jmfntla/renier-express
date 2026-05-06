# Renier Express — Technical Specification for Development Agents

**Document Type:** Implementation Blueprint for AI Coding Agents  
**Version:** 3.0  
**Date:** April 28, 2026  
**Project:** Renier Express: A Mobile-Based Scheduled and Batch Delivery Management Platform  
**Target Audience:** Claude Code, Cursor, Windsurf, Copilot, or any AI coding agent tasked with implementing this system  
**Authority:** This document is the authoritative technical specification. If any attached context file conflicts with this document, this document takes precedence.

---

## 0. AGENT INSTRUCTIONS

You are building a delivery management platform for an informal motorcycle-based courier service in the Philippines. Read this entire document before writing any code. Every section is interconnected. Do not skip sections.

**Non-negotiable rules:**
1. The system is mobile-only. There is no web frontend. Do not create one.
2. Three user roles exist: Admin, Member, Rider. No other roles. A "Buyer" role was explicitly removed.
3. All users must be registered DCPH (Diecast Car Collectors of the Philippines) members. There are no anonymous or guest users.
4. The backend is NestJS (TypeScript). The mobile client is Flutter (Dart). The clustering/optimization service is Python. Do not substitute frameworks.
5. Supabase is the managed database, auth, and realtime provider. Do not self-host it. Do not use Firebase, MongoDB, or any alternative.
6. DBSCAN and OR-Tools are classical algorithms, NOT machine learning. They work from day one with zero training data.
7. Prophet and XGBoost are AI/ML components. They are fully implemented with training pipelines, model inference, and user-facing outputs. Prophet is an admin-facing capacity planning and operational analytics tool. It does NOT gate the member-facing booking date picker. Booking date availability is determined by comparing confirmed order counts against an admin-adjustable daily capacity limit. During the cold-start period (before sufficient historical data accumulates), Prophet forecasts are unavailable on the admin dashboard, and XGBoost falls back to a static delivery time estimate. Build the admin AI dashboard with model accuracy metrics, data collection progress, forecast charts, historical demand pattern analysis, and daily capacity override controls.
8. Payment processing does not exist in this system. There is only a paid/unpaid acknowledgment field at proof of delivery.
9. No em dashes in any user-facing string or documentation. No semicolons in prose. No contractions.

---

## 1. SYSTEM OVERVIEW

### 1.1 What This System Does

Renier Express replaces a chat-based delivery workflow (screenshots, group chats, manual forwarding) with a structured digital platform. The client is Mr. Renier Alvarez, who runs an informal motorcycle courier service for the DCPH collector community.

**The core pipeline:**
1. A Member submits a delivery booking (pickup address, dropoff address, recipient details, preferred date, item description).
2. The system geocodes both addresses, validates capacity for the requested date by comparing confirmed order counts against the admin-adjustable daily capacity limit, and confirms the order.
3. At the daily cutoff time (configurable, default 8:00 PM), the system assigns each order to the nearest sorting hub (Bulacan or Makati) based on dropoff coordinates.
4. DBSCAN clusters all stops scheduled for the next day into geographic batches.
5. Each batch is mapped to a rider based on pre-assigned coverage zones. The Admin reviews and confirms or overrides.
6. OR-Tools solves the Vehicle Routing Problem (VRP) for each batch to produce an optimized stop sequence.
7. Riders receive their routes on the mobile app, execute pickups and deliveries, and submit status updates at each stop.
8. Proof of delivery is captured (photo, remarks, timestamp, e-signature).
9. Notifications are pushed to relevant parties at each status change via FCM.

### 1.2 Operational Scale

- 8 riders (including Mr. Alvarez)
- 500-600 deliveries per week (~2,400/month)
- Coverage: NCR (Metro Manila), Bulacan, Pampanga, Laguna, Rizal, Cavite
- Two sorting hubs: Bulacan (primary, Mr. Alvarez's residence) and Makati (secondary, daytime only)
- Flat delivery fee: 100 PHP per delivery
- Rider commission: 50 PHP per completed delivery (50% of fee)
- Items: Diecast cars, Hot Wheels, Tomica, figures, toy collectibles only. No perishables. No general parcels.

### 1.3 User Roles

| Role | Count | Interface | Description |
|------|-------|-----------|-------------|
| Admin | 1 (Mr. Alvarez) | Flutter mobile app | Full system access: member verification, batch management, rider assignment, analytics, system configuration |
| Member | ~200-300 active | Flutter mobile app | Verified DCPH participants who submit delivery bookings, track order status, view history |
| Rider | 8 | Flutter mobile app (rider features are mobile-only) | Delivery team: receive batch assignments, execute pickups/deliveries, capture POD, view earnings |

---

## 2. TECH STACK AND INFRASTRUCTURE

### 2.1 Confirmed Stack

| Layer | Technology | Version | Purpose |
|-------|-----------|---------|---------|
| Mobile client | Flutter | 3.x (latest stable) | Sole user interface for all three roles |
| Backend API | NestJS | 10.x | REST API, WebSocket gateway, business logic, FCM dispatch |
| Database | Supabase (PostgreSQL 15) | Managed cloud | Primary data store, Row Level Security, Realtime subscriptions |
| Authentication | Supabase Auth | Managed cloud | Email/password auth with custom claims for role-based access |
| File storage | Supabase Storage | Pro tier (100 GB) | DCPH ID images, item photos, POD photos, and e-signature images |
| Realtime | Supabase Realtime | Managed cloud | GPS location streaming, live status updates |
| Clustering | scikit-learn DBSCAN | Python 3.11+ | Geographic clustering of delivery stops into batches |
| Route optimization | Google OR-Tools | Python 3.11+ | VRP solver for optimal stop sequencing per batch |
| Maps | Google Maps Platform | Latest | Geocoding API, Places Autocomplete, Routes API, Maps SDK for Flutter |
| Push notifications | Firebase Cloud Messaging (FCM) | Latest | Push notifications to all three roles |
| GPS tracking | Flutter location services | Latest | Rider location transmission during Out for Delivery status |
| E-signature | Flutter signature capture (e.g., `signature_pad` or `hand_signature`) | Latest | Digital signature from receiver at proof of delivery |
| Offline caching | Hive | Latest | Local caching of assigned routes and delivery details for riders |
| Hosting (backend) | Railway (Hobby plan) | Managed PaaS | NestJS + Python services deployment |
| Hosting (database + storage) | Supabase Cloud | Pro tier | Managed PostgreSQL, Auth, Realtime, and Storage |
| Version control | GitHub | N/A | GitHub Flow branching strategy |

### 2.2 Infrastructure Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    FLUTTER MOBILE APP                    │
│         (Admin / Member / Rider - role-based UI)         │
│                                                         │
│  Google Maps SDK (free, unlimited)                       │
│  FCM Client SDK                                         │
│  Hive (offline cache)                                   │
│  Signature Pad                                          │
│  Camera + Image Picker (compressed POD photos)          │
│  Location Services (GPS streaming)                      │
└──────────────────────┬──────────────────────────────────┘
                       │ HTTPS / WSS
                       ▼
┌─────────────────────────────────────────────────────────┐
│                 NESTJS BACKEND (Railway)                  │
│                                                         │
│  Modules:                                               │
│  ├── AuthModule (Supabase Auth integration)             │
│  ├── UserModule (member/rider/admin CRUD)               │
│  ├── BookingModule (order lifecycle)                    │
│  ├── BatchModule (DBSCAN trigger, batch CRUD)           │
│  ├── RouteModule (OR-Tools trigger, route CRUD)         │
│  ├── StatusModule (13-state machine, transitions)       │
│  ├── NotificationModule (FCM dispatch)                  │
│  ├── GPSModule (WebSocket gateway, location relay)      │
│  ├── UploadModule (Supabase Storage proxy for images)    │
│  ├── AnalyticsModule (dashboard data aggregation)       │
│  ├── AIModule (demand forecasting, delivery time estimation) │
│  └── ConfigModule (system settings, cutoff times)       │
│                                                         │
│  Python subprocess calls for:                           │
│  ├── DBSCAN clustering                                  │
│  └── OR-Tools VRP solving                               │
└──────────┬────────────────────────┬─────────────────────┘
           │                        │
           ▼                        ▼
┌─────────────────────┐  ┌─────────────────────────────────┐
│   SUPABASE CLOUD    │  │      EXTERNAL SERVICES          │
│                     │  │                                 │
│  PostgreSQL 15      │  │  Google Maps Platform           │
│  Auth (JWT + RBAC)  │  │  ├── Geocoding API              │
│  Realtime (WS)      │  │  ├── Places Autocomplete        │
│  Row Level Security │  │  └── Routes API                 │
│  Storage buckets    │  │                                 │
│  (private + signed  │  │  Firebase Cloud Messaging       │
│   URL access)       │  │                                 │
└─────────────────────┘  └─────────────────────────────────┘
```

### 2.3 Python Service Architecture

The Python code for DBSCAN and OR-Tools runs as a subprocess spawned by NestJS. It is NOT a separate HTTP microservice. NestJS calls the Python script via `child_process.execFile()`, passing JSON input via a temporary file or stdin, and reading JSON output from stdout.

```
NestJS BatchService
  │
  ├── Writes input JSON (stop coordinates, parameters) to temp file
  ├── Spawns: python3 /app/python/cluster.py --input /tmp/input.json
  ├── Reads stdout JSON (cluster assignments)
  └── Parses and stores batch records in Supabase

NestJS RouteService
  │
  ├── Writes input JSON (batch stops, distance matrix) to temp file
  ├── Spawns: python3 /app/python/optimize.py --input /tmp/input.json
  ├── Reads stdout JSON (optimized stop sequence)
  └── Stores route in Supabase, notifies rider
```

**Directory structure for Python scripts within the NestJS project:**
```
/app
├── src/                    # NestJS source
│   ├── modules/
│   │   ├── batch/
│   │   ├── route/
│   │   └── ...
├── python/                 # Python scripts (same repo)
│   ├── requirements.txt    # scikit-learn, ortools, numpy, prophet, xgboost, pandas, joblib
│   ├── cluster.py          # DBSCAN clustering entry point
│   ├── optimize.py         # OR-Tools VRP entry point
│   ├── forecast.py         # Prophet demand forecasting: train + predict
│   ├── estimate.py         # XGBoost delivery time estimation: train + predict
│   ├── models/             # Serialized model files (joblib)
│   │   ├── prophet_model.json
│   │   └── xgboost_model.json
│   └── utils/
│       ├── distance.py     # Google Distance Matrix API calls
│       └── geo.py          # Coordinate utilities
├── package.json
├── tsconfig.json
└── Dockerfile              # Multi-stage: Node + Python
```

**Dockerfile (multi-runtime):**
```dockerfile
FROM node:20-slim AS base

# Install Python
RUN apt-get update && apt-get install -y python3 python3-pip python3-venv && \
    python3 -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

# Install Python dependencies
COPY python/requirements.txt /app/python/requirements.txt
RUN pip install --no-cache-dir -r /app/python/requirements.txt

# Install Node dependencies
WORKDIR /app
COPY package*.json ./
RUN npm ci --only=production

# Copy application code
COPY . .
RUN npm run build

EXPOSE 3000
CMD ["node", "dist/main.js"]
```

---

## 3. DATABASE SCHEMA

### 3.1 Supabase PostgreSQL Schema

All tables use UUID primary keys generated by `gen_random_uuid()`. All timestamps are `timestamptz` (UTC). Soft deletes use a `deleted_at` column where applicable.

```sql
-- ============================================================
-- ENUMS
-- ============================================================

CREATE TYPE user_role AS ENUM ('admin', 'member', 'rider');

CREATE TYPE registration_status AS ENUM ('pending', 'approved', 'rejected');

CREATE TYPE order_status AS ENUM (
  'order_placed',
  'confirmed',
  'batched',
  'assigned',
  'picked_up',
  'in_transit',
  'arrived_at_hub',
  'out_for_delivery',
  'delivered',
  'failed_attempt',
  'rescheduled',
  'returned_to_sender',
  'cancelled'
);

CREATE TYPE stop_type AS ENUM ('pickup', 'delivery');

CREATE TYPE time_window AS ENUM ('morning', 'afternoon', 'evening');

CREATE TYPE hub_id AS ENUM ('bulacan', 'makati');

CREATE TYPE insertion_type AS ENUM ('standard', 'priority');

CREATE TYPE payment_status AS ENUM ('paid', 'unpaid');

-- ============================================================
-- USERS AND PROFILES
-- ============================================================

CREATE TABLE profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_id UUID NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
  role user_role NOT NULL DEFAULT 'member',
  full_name TEXT NOT NULL,
  contact_number TEXT NOT NULL,
  email TEXT NOT NULL,
  registration_status registration_status NOT NULL DEFAULT 'pending',
  dcph_id_photo_path TEXT,           -- Supabase Storage object path of uploaded DCPH ID
  rejection_reason TEXT,
  invite_link_id UUID,               -- FK to invite_links if registered via invite
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE addresses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  label TEXT NOT NULL,                -- e.g., "Home", "Office", "Mom's House"
  formatted_address TEXT NOT NULL,
  latitude DOUBLE PRECISION NOT NULL,
  longitude DOUBLE PRECISION NOT NULL,
  place_id TEXT,                      -- Google Place ID for deduplication
  notes TEXT,                         -- "Gate code: 1234", "Second floor"
  is_default BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE invite_links (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_by UUID NOT NULL REFERENCES profiles(id),
  token TEXT NOT NULL UNIQUE,         -- Unique token for the invite URL
  expires_at TIMESTAMPTZ NOT NULL,
  used_by UUID REFERENCES profiles(id),
  used_at TIMESTAMPTZ,
  is_expired BOOLEAN GENERATED ALWAYS AS (expires_at < now()) STORED,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- RIDER-SPECIFIC
-- ============================================================

CREATE TABLE rider_profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL UNIQUE REFERENCES profiles(id) ON DELETE CASCADE,
  coverage_zone JSONB NOT NULL,       -- GeoJSON polygon or list of barangay/city names
  is_available BOOLEAN NOT NULL DEFAULT true,
  vehicle_plate TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- ORDERS
-- ============================================================

CREATE TABLE orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_code TEXT NOT NULL UNIQUE, -- Human-readable: "RE-20260422-0001"
  sender_id UUID NOT NULL REFERENCES profiles(id),
  recipient_id UUID REFERENCES profiles(id), -- Nullable if recipient is not a registered member
  recipient_name TEXT NOT NULL,
  recipient_contact TEXT NOT NULL,
  
  -- Addresses (denormalized for immutability after booking)
  pickup_address TEXT NOT NULL,
  pickup_latitude DOUBLE PRECISION NOT NULL,
  pickup_longitude DOUBLE PRECISION NOT NULL,
  dropoff_address TEXT NOT NULL,
  dropoff_latitude DOUBLE PRECISION NOT NULL,
  dropoff_longitude DOUBLE PRECISION NOT NULL,
  
  -- Scheduling
  preferred_pickup_date DATE NOT NULL,
  preferred_delivery_date DATE NOT NULL,
  time_window_preference time_window,  -- Soft constraint, not enforced by optimizer
  
  -- Item
  item_description TEXT NOT NULL,
  item_photo_path TEXT,                -- Optional Supabase Storage object path of the item photo
  
  -- Routing
  assigned_hub hub_id,
  
  -- Status
  current_status order_status NOT NULL DEFAULT 'order_placed',
  failed_attempt_count INT NOT NULL DEFAULT 0,
  
  -- Payment
  payment_status payment_status,       -- Set at POD, null until delivery
  
  -- Intra-day insertion
  is_intraday_insertion BOOLEAN NOT NULL DEFAULT false,
  insertion_type insertion_type,
  insertion_accepted_by_rider BOOLEAN,
  
  -- Metadata
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  cancelled_at TIMESTAMPTZ,
  cancelled_by UUID REFERENCES profiles(id),
  cancellation_reason TEXT
);

-- ============================================================
-- ORDER STATUS HISTORY (audit trail)
-- ============================================================

CREATE TABLE order_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  from_status order_status,
  to_status order_status NOT NULL,
  changed_by UUID REFERENCES profiles(id),  -- Who triggered the change
  remarks TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- STOPS (the unit that DBSCAN and OR-Tools operate on)
-- ============================================================

CREATE TABLE stops (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  type stop_type NOT NULL,            -- 'pickup' or 'delivery'
  scheduled_date DATE NOT NULL,
  
  -- Location (copied from order at creation, immutable)
  address TEXT NOT NULL,
  latitude DOUBLE PRECISION NOT NULL,
  longitude DOUBLE PRECISION NOT NULL,
  
  -- Contact for this stop
  contact_name TEXT NOT NULL,
  contact_number TEXT NOT NULL,
  
  -- Batch and route assignment
  batch_id UUID REFERENCES batches(id),
  route_sequence_index INT,           -- Position in the optimized route (0-based)
  
  -- Hub assignment
  assigned_hub hub_id,
  
  -- Execution
  is_completed BOOLEAN NOT NULL DEFAULT false,
  completed_at TIMESTAMPTZ,
  rider_remarks TEXT,
  
  -- Metadata
  time_window_preference time_window,
  is_priority BOOLEAN NOT NULL DEFAULT false,  -- Rescheduled stops are priority
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- BATCHES
-- ============================================================

CREATE TABLE batches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_date DATE NOT NULL,
  assigned_hub hub_id NOT NULL,
  assigned_rider_id UUID REFERENCES rider_profiles(id),
  
  -- DBSCAN metadata
  cluster_label INT,                  -- DBSCAN cluster ID (-1 for noise)
  is_manually_created BOOLEAN NOT NULL DEFAULT false,
  
  -- Status
  is_confirmed BOOLEAN NOT NULL DEFAULT false,  -- Admin has confirmed assignments
  is_route_optimized BOOLEAN NOT NULL DEFAULT false,
  
  -- Stats
  stop_count INT NOT NULL DEFAULT 0,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- PROOF OF DELIVERY
-- ============================================================

CREATE TABLE proof_of_delivery (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL UNIQUE REFERENCES orders(id),
  stop_id UUID NOT NULL REFERENCES stops(id),
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  
  photo_path TEXT NOT NULL,            -- Supabase Storage object path of the POD photo
  signature_path TEXT NOT NULL,        -- Supabase Storage object path of the e-signature image
  remarks TEXT,                        -- "delivered, paid" / "left with guard"
  payment_status payment_status NOT NULL,
  
  captured_at TIMESTAMPTZ NOT NULL,    -- Timestamp from rider's device
  latitude DOUBLE PRECISION,           -- GPS at time of capture
  longitude DOUBLE PRECISION,          -- GPS at time of capture
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- RIDER GPS TRACKING
-- ============================================================

CREATE TABLE rider_locations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  latitude DOUBLE PRECISION NOT NULL,
  longitude DOUBLE PRECISION NOT NULL,
  accuracy DOUBLE PRECISION,           -- GPS accuracy in meters
  heading DOUBLE PRECISION,            -- Compass heading in degrees
  speed DOUBLE PRECISION,              -- Speed in m/s
  recorded_at TIMESTAMPTZ NOT NULL,    -- Device timestamp
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Partition or TTL: rider_locations should be pruned after 7 days.
-- Implement a daily cron job or Supabase Edge Function to DELETE WHERE created_at < now() - interval '7 days'.

-- ============================================================
-- NOTIFICATIONS
-- ============================================================

CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  recipient_id UUID NOT NULL REFERENCES profiles(id),
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  data JSONB,                          -- Payload (order_id, status, deep link path)
  is_read BOOLEAN NOT NULL DEFAULT false,
  is_persistent_alert BOOLEAN NOT NULL DEFAULT false,  -- For admin re-alerts
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- FCM DEVICE TOKENS
-- ============================================================

CREATE TABLE device_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  token TEXT NOT NULL,
  platform TEXT NOT NULL,              -- 'android' or 'ios'
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE(profile_id, token)
);

-- ============================================================
-- SYSTEM CONFIGURATION
-- ============================================================

CREATE TABLE system_config (
  key TEXT PRIMARY KEY,
  value JSONB NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_by UUID REFERENCES profiles(id)
);

-- Default configuration entries:
-- INSERT INTO system_config (key, value) VALUES
--   ('daily_cutoff_time', '"20:00"'),
--   ('max_stops_per_batch', '25'),
--   ('min_stops_per_batch', '2'),
--   ('dbscan_eps_km', '3.0'),
--   ('dbscan_min_samples', '2'),
--   ('max_failed_attempts', '3'),
--   ('intraday_max_delay_minutes', '30'),
--   ('daily_capacity_limit', '150'),        -- Default daily capacity limit, admin-adjustable per date
--   ('default_delivery_window_minutes', '60'), -- Rule-based fallback during XGBoost cold-start
--   ('ai_prophet_enabled', 'false'),        -- Auto-enabled when training threshold met
--   ('ai_xgboost_enabled', 'false'),        -- Auto-enabled when training threshold met
--   ('ai_data_collection_count', '0'),
--   ('ai_prophet_threshold', '90'),         -- Days of booking data before Prophet activates
--   ('ai_xgboost_threshold', '200'),        -- Completed deliveries before XGBoost activates
--   ('ai_prophet_mape', 'null'),            -- Last trained model MAPE
--   ('ai_xgboost_mae', 'null'),             -- Last trained model MAE
--   ('ai_last_retrain_date', 'null');

-- ============================================================
-- DAILY CAPACITY OVERRIDES
-- ============================================================

CREATE TABLE daily_capacity_overrides (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  target_date DATE NOT NULL UNIQUE,
  capacity_limit INT NOT NULL,           -- Admin-set capacity for this specific date
  reason TEXT,                           -- Optional: "Expected high demand per forecast", "Rider unavailable"
  set_by UUID NOT NULL REFERENCES profiles(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- AI DATA COLLECTION AND TRAINING
-- ============================================================

CREATE TABLE ai_training_data (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES orders(id),
  
  -- Features for XGBoost delivery time estimation
  distance_km DOUBLE PRECISION,
  day_of_week INT,                     -- 0=Monday, 6=Sunday
  hour_of_day INT,                     -- 0-23
  area_cluster INT,                    -- DBSCAN cluster label
  batch_size INT,                      -- Number of stops in the batch
  stop_sequence_position INT,
  
  -- Target variable
  actual_delivery_duration_minutes DOUBLE PRECISION,  -- From out_for_delivery to delivered
  
  -- For Prophet demand forecasting
  booking_date DATE,
  booking_count_for_date INT,          -- Aggregated daily count
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ============================================================
-- INDEXES
-- ============================================================

CREATE INDEX idx_orders_sender ON orders(sender_id);
CREATE INDEX idx_orders_status ON orders(current_status);
CREATE INDEX idx_orders_pickup_date ON orders(preferred_pickup_date);
CREATE INDEX idx_orders_delivery_date ON orders(preferred_delivery_date);
CREATE INDEX idx_orders_reference ON orders(reference_code);
CREATE INDEX idx_stops_batch ON stops(batch_id);
CREATE INDEX idx_stops_date ON stops(scheduled_date);
CREATE INDEX idx_stops_order ON stops(order_id);
CREATE INDEX idx_batches_date ON batches(batch_date);
CREATE INDEX idx_batches_rider ON batches(assigned_rider_id);
CREATE INDEX idx_notifications_recipient ON notifications(recipient_id, is_read);
CREATE INDEX idx_rider_locations_rider_time ON rider_locations(rider_id, recorded_at DESC);
CREATE INDEX idx_status_history_order ON order_status_history(order_id);
CREATE INDEX idx_profiles_auth ON profiles(auth_id);
CREATE INDEX idx_profiles_role ON profiles(role);
```

### 3.2 Row Level Security (RLS) Policies

Every table must have RLS enabled. The following policies control data access based on the authenticated user's role (stored as a custom claim in the Supabase JWT).

```sql
-- Enable RLS on all tables
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE stops ENABLE ROW LEVEL SECURITY;
ALTER TABLE batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE proof_of_delivery ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE rider_locations ENABLE ROW LEVEL SECURITY;
-- (apply to all other tables similarly)

-- PROFILES: Users can read their own profile. Admin can read all.
CREATE POLICY profiles_self_read ON profiles
  FOR SELECT USING (auth.uid() = auth_id);
  
CREATE POLICY profiles_admin_read ON profiles
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE auth_id = auth.uid() AND role = 'admin')
  );

-- ORDERS: Sender can read their own orders. Rider can read orders in their assigned batches. Admin can read all.
CREATE POLICY orders_sender_read ON orders
  FOR SELECT USING (sender_id = (SELECT id FROM profiles WHERE auth_id = auth.uid()));

CREATE POLICY orders_admin_all ON orders
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE auth_id = auth.uid() AND role = 'admin')
  );

-- RIDER LOCATIONS: Only admin and the booking member (during Out for Delivery) can read.
CREATE POLICY rider_locations_admin ON rider_locations
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE auth_id = auth.uid() AND role = 'admin')
  );

-- NOTIFICATIONS: Users can only read their own notifications.
CREATE POLICY notifications_self ON notifications
  FOR SELECT USING (
    recipient_id = (SELECT id FROM profiles WHERE auth_id = auth.uid())
  );
```

**Note to agent:** The RLS policies above are simplified examples. Implement the full set covering INSERT, UPDATE, DELETE for each table according to the role matrix. The NestJS backend uses the Supabase `service_role` key for administrative operations that bypass RLS (batch creation, order status updates triggered by system events). The Flutter client uses the `anon` key and relies on RLS for data isolation.

---

## 4. NESTJS BACKEND MODULES

### 4.1 Project Structure

```
src/
├── main.ts
├── app.module.ts
├── common/
│   ├── guards/
│   │   ├── auth.guard.ts              # Validates Supabase JWT
│   │   ├── roles.guard.ts             # Checks user role from JWT claims
│   │   └── role.decorator.ts          # @Roles('admin', 'rider') decorator
│   ├── interceptors/
│   │   └── transform.interceptor.ts   # Standardize API response format
│   ├── filters/
│   │   └── http-exception.filter.ts
│   ├── dto/
│   │   └── pagination.dto.ts
│   ├── constants/
│   │   ├── status-transitions.ts      # Valid state machine transitions
│   │   └── config-keys.ts
│   └── utils/
│       ├── reference-code.ts          # Generate "RE-YYYYMMDD-NNNN" codes
│       ├── haversine.ts               # Distance calculation
│       └── hub-assignment.ts          # Determine nearest hub from coordinates
├── modules/
│   ├── auth/
│   │   ├── auth.module.ts
│   │   ├── auth.controller.ts         # POST /auth/register, POST /auth/login
│   │   ├── auth.service.ts            # Supabase Auth wrapper
│   │   └── dto/
│   │       ├── register.dto.ts
│   │       └── login.dto.ts
│   ├── user/
│   │   ├── user.module.ts
│   │   ├── user.controller.ts         # GET /users/me, PATCH /users/me, GET /users (admin)
│   │   ├── user.service.ts
│   │   ├── admin-verification.controller.ts  # POST /admin/verify/:id, POST /admin/reject/:id
│   │   └── dto/
│   │       ├── update-profile.dto.ts
│   │       └── verify-user.dto.ts
│   ├── invite/
│   │   ├── invite.module.ts
│   │   ├── invite.controller.ts       # POST /admin/invites (create), GET /invites/:token (validate)
│   │   └── invite.service.ts
│   ├── address/
│   │   ├── address.module.ts
│   │   ├── address.controller.ts      # CRUD /addresses
│   │   └── address.service.ts
│   ├── booking/
│   │   ├── booking.module.ts
│   │   ├── booking.controller.ts      # POST /bookings, GET /bookings, GET /bookings/:id
│   │   ├── booking.service.ts
│   │   ├── intraday.controller.ts     # POST /bookings/intraday
│   │   ├── intraday.service.ts
│   │   └── dto/
│   │       ├── create-booking.dto.ts
│   │       └── intraday-booking.dto.ts
│   ├── batch/
│   │   ├── batch.module.ts
│   │   ├── batch.controller.ts        # POST /admin/batches/generate, PATCH /admin/batches/:id
│   │   ├── batch.service.ts           # Calls Python DBSCAN subprocess
│   │   └── dto/
│   │       ├── generate-batches.dto.ts
│   │       ├── update-batch.dto.ts
│   │       └── move-stop.dto.ts
│   ├── route/
│   │   ├── route.module.ts
│   │   ├── route.controller.ts        # POST /admin/routes/optimize/:batchId, GET /rider/route/today
│   │   ├── route.service.ts           # Calls Python OR-Tools subprocess
│   │   └── dto/
│   ├── status/
│   │   ├── status.module.ts
│   │   ├── status.controller.ts       # PATCH /orders/:id/status
│   │   ├── status.service.ts          # Enforces state machine transitions
│   │   └── status-machine.ts          # Transition rules (see Section 5)
│   ├── pod/
│   │   ├── pod.module.ts
│   │   ├── pod.controller.ts          # POST /orders/:id/pod
│   │   ├── pod.service.ts
│   │   └── dto/
│   │       └── create-pod.dto.ts
│   ├── notification/
│   │   ├── notification.module.ts
│   │   ├── notification.controller.ts # GET /notifications, PATCH /notifications/:id/read
│   │   ├── notification.service.ts    # FCM dispatch logic
│   │   └── fcm.service.ts            # Firebase Admin SDK wrapper
│   ├── gps/
│   │   ├── gps.module.ts
│   │   ├── gps.gateway.ts            # WebSocket gateway for GPS streaming
│   │   └── gps.service.ts            # Store and relay rider locations
│   ├── upload/
│   │   ├── upload.module.ts
│   │   ├── upload.controller.ts       # POST /upload/image (proxy to Supabase Storage)
│   │   └── upload.service.ts
│   ├── rider/
│   │   ├── rider.module.ts
│   │   ├── rider.controller.ts        # GET /rider/earnings, GET /rider/route/today
│   │   ├── rider.service.ts
│   │   └── dto/
│   ├── analytics/
│   │   ├── analytics.module.ts
│   │   ├── analytics.controller.ts    # GET /admin/analytics/dashboard
│   │   └── analytics.service.ts
│   ├── ai/
│   │   ├── ai.module.ts
│   │   ├── ai.controller.ts           # GET /ai/forecast, GET /ai/eta, POST /admin/ai/retrain
│   │   ├── ai.service.ts             # Manages cold-start fallback, model inference, retraining triggers
│   │   └── dto/
│   └── config/
│       ├── config.module.ts
│       ├── config.controller.ts       # GET /admin/config, PATCH /admin/config/:key
│       └── config.service.ts
├── supabase/
│   ├── supabase.module.ts
│   └── supabase.service.ts           # Supabase client initialization (anon + service_role)
└── python/
    ├── cluster.py
    ├── optimize.py
    ├── forecast.py               # Prophet training + prediction
    ├── estimate.py               # XGBoost training + prediction
    ├── requirements.txt
    ├── models/                   # Serialized model files
    │   ├── prophet_model.pkl
    │   └── xgboost_model.pkl
    └── utils/
        ├── distance.py
        └── geo.py
```

### 4.2 Module Specifications

#### 4.2.1 AuthModule

**Purpose:** Handle user registration and authentication via Supabase Auth.

**Endpoints:**

| Method | Path | Auth | Role | Description |
|--------|------|------|------|-------------|
| POST | /auth/register | None | None | Register a new user. Creates Supabase Auth user + profiles row with `pending` status. Requires either a DCPH ID photo upload or a valid invite code. |
| POST | /auth/register/invite/:token | None | None | Legacy alias for invite-code registration. Validates token, creates user, auto-approves. |
| POST | /auth/login | None | None | Login with email/password. Returns Supabase JWT. |
| POST | /auth/refresh | Bearer | Any | Refresh the Supabase JWT. |
| POST | /auth/logout | Bearer | Any | Invalidate the current session. |

**Registration flow detail:**
1. Client sends: `{ email, password, full_name, contact_number, dcph_id_photo_path? , invite_code? }`.
2. Backend calls `supabase.auth.signUp({ email, password })` to create the auth user.
3. If the user does not provide a DCPH ID photo, they must provide a valid invite code instead.
4. Backend inserts a `profiles` row with `registration_status = 'pending'` and `role = 'member'` unless a valid invite code is used.
5. If a DCPH ID photo is provided, upload it to Supabase Storage and store the object path in `dcph_id_photo_path`. Generate a signed URL only when the image needs to be viewed by an authorized user.
6. Backend sends an FCM notification to the Admin: "New registration pending: [full_name]" for photo-based pending registrations.
7. The user cannot use the app until the Admin approves their registration unless a valid invite code fast-tracks the account.

**Invite code registration flow:**
1. Admin generates an invite code via `POST /admin/invite-codes`. This creates a row in `invite_links` with a unique token and expiration.
2. Admin sends the code to the person manually.
3. The person enters the code in the registration screen if they do not have a DCPH ID photo available.
4. Registration proceeds as above, but `registration_status` is set to `'approved'` immediately. The `invite_links.used_by` and `used_at` fields are updated.

#### 4.2.2 BookingModule

**Purpose:** Handle the creation and management of delivery orders.

**Endpoints:**

| Method | Path | Auth | Role | Description |
|--------|------|------|------|-------------|
| POST | /bookings | Bearer | Member | Create a new booking |
| GET | /bookings | Bearer | Member | List own bookings (paginated, filterable by status) |
| GET | /bookings/:id | Bearer | Member, Admin | Get booking detail |
| GET | /admin/bookings | Bearer | Admin | List all bookings (paginated, filterable) |
| PATCH | /bookings/:id/cancel | Bearer | Member, Admin | Cancel a booking (only if status is order_placed or confirmed) |
| POST | /bookings/intraday | Bearer | Member | Submit a same-day pickup request for possible insertion into an active route |

**Create booking flow:**
1. Client sends: `{ pickup_address, pickup_lat, pickup_lng, dropoff_address, dropoff_lat, dropoff_lng, recipient_name, recipient_contact, recipient_id?, preferred_pickup_date, preferred_delivery_date, time_window_preference?, item_description, item_photo_path? }`. The optional item photo is uploaded first to Supabase Storage via the UploadModule, then its object path is included in the booking payload.
2. Backend validates:
   - The sender (authenticated user) has `registration_status = 'approved'`.
   - `preferred_pickup_date` is at least tomorrow.
   - `preferred_delivery_date` is on or after `preferred_pickup_date`.
   - Capacity for `preferred_delivery_date` is not exceeded. The system checks for a date-specific override in `daily_capacity_overrides`. If one exists, that capacity limit is used. Otherwise, the default `system_config.daily_capacity_limit` applies. The confirmed order count for the date is compared against the applicable limit.
3. Backend geocodes both addresses using Google Geocoding API (if lat/lng not provided by client).
4. Backend determines `assigned_hub` based on dropoff coordinates:
   - If dropoff is closer to Bulacan hub coordinates: `assigned_hub = 'bulacan'`.
   - If dropoff is closer to Makati hub coordinates: `assigned_hub = 'makati'`.
   - Hub coordinates are stored in `system_config`.
5. Backend generates a unique `reference_code`: "RE-YYYYMMDD-NNNN" (date + zero-padded daily sequence).
6. Backend creates the `orders` row with `current_status = 'order_placed'`.
7. Backend creates two `stops` rows:
   - A pickup stop with `type = 'pickup'`, `scheduled_date = preferred_pickup_date`, location = sender's address.
   - A delivery stop with `type = 'delivery'`, `scheduled_date = preferred_delivery_date`, location = recipient's address.
8. Backend transitions the order to `confirmed` and records in `order_status_history`.
9. Backend sends FCM notifications:
   - To the Admin: "New booking [reference_code] from [sender_name]".
   - To the Member (sender): "Your booking [reference_code] has been confirmed".
10. Backend inserts a row into `ai_training_data` with `booking_date` and updates the daily booking count (for future Prophet training).

**Intra-day insertion flow:**
1. Member submits a **same-day pickup request** for today's date. This is a pickup-side exception to the normal rule that the preferred pickup date starts at tomorrow.
2. The client must not present same-day pickup as guaranteed. The UI label should be equivalent to `Request Same-Day Pickup`, not `Book Same-Day Pickup`.
3. Backend checks whether at least one rider is currently projected to be within 30 minutes of the pickup location.
4. If no rider is within 30 minutes, the same-day request is not offered or is rejected immediately. The member is prompted to choose a pickup date of tomorrow or later.
5. If a rider is within 30 minutes, backend finds the active batch or route for that rider's hub and geographic area.
6. Backend calls OR-Tools to simulate inserting the new pickup stop into the existing route.
7. If the insertion delays remaining stops by more than 30 minutes (configurable via `system_config.intraday_max_delay_minutes`), the request is auto-deferred. The member is notified that same-day pickup could not be confirmed and must choose tomorrow or a later pickup date.
8. If the delay is acceptable:
   - For `standard` insertions: the nearby rider receives an FCM notification to accept or decline. The request remains pending until the rider responds.
   - For `priority` insertions (admin-flagged): the rider receives an urgency indicator but still accepts or declines.
9. If the rider accepts, the pickup stop is inserted into the active route and the booking proceeds.
10. If the rider declines or does not respond within the configured timeout, the request falls back to a pickup date of tomorrow or later.

#### 4.2.3 BatchModule

**Purpose:** Generate and manage delivery batches using DBSCAN clustering.

**Endpoints:**

| Method | Path | Auth | Role | Description |
|--------|------|------|------|-------------|
| POST | /admin/batches/generate | Bearer | Admin | Trigger DBSCAN for a given date |
| GET | /admin/batches | Bearer | Admin | List batches for a date |
| GET | /admin/batches/:id | Bearer | Admin | Get batch detail with stops |
| PATCH | /admin/batches/:id | Bearer | Admin | Update batch (assign rider, confirm) |
| POST | /admin/batches/:id/split | Bearer | Admin | Split a batch into two |
| POST | /admin/batches/merge | Bearer | Admin | Merge two batches |
| PATCH | /admin/stops/:id/move | Bearer | Admin | Move a stop to a different batch |
| POST | /admin/batches/create-manual | Bearer | Admin | Manually create a new batch |

**DBSCAN generation flow:**
1. Admin triggers batch generation for a specific date.
2. Backend queries all stops with `scheduled_date = target_date` and `batch_id IS NULL`.
3. Backend separates stops by hub assignment (`bulacan` vs `makati`).
4. For each hub pool, backend calls the Python DBSCAN subprocess:

**Input JSON to `cluster.py`:**
```json
{
  "stops": [
    {
      "id": "uuid-1",
      "latitude": 14.5995,
      "longitude": 120.9842,
      "type": "pickup",
      "time_window": "morning",
      "is_priority": false
    }
  ],
  "params": {
    "eps_km": 3.0,
    "min_samples": 2
  }
}
```

**Output JSON from `cluster.py`:**
```json
{
  "clusters": [
    {
      "cluster_id": 0,
      "stop_ids": ["uuid-1", "uuid-3", "uuid-7"]
    },
    {
      "cluster_id": 1,
      "stop_ids": ["uuid-2", "uuid-5"]
    }
  ],
  "noise": ["uuid-4", "uuid-6"]
}
```

5. Backend creates `batches` rows for each cluster.
6. Backend assigns `batch_id` on each stop.
7. Noise points (stops that DBSCAN could not cluster) are flagged for manual admin assignment. The admin sees these as "Unassigned Stops" on the batch management screen.
8. Backend maps each batch to a suggested rider based on geographic overlap between the batch centroid and `rider_profiles.coverage_zone`.
9. Admin reviews batches on the mobile app, makes adjustments, and confirms assignments.

**Python `cluster.py` implementation:**
```python
import json
import sys
import numpy as np
from sklearn.cluster import DBSCAN

def cluster_stops(input_data):
    stops = input_data["stops"]
    params = input_data["params"]
    
    if len(stops) == 0:
        return {"clusters": [], "noise": []}
    
    coords = np.array([[s["latitude"], s["longitude"]] for s in stops])
    
    # Convert eps from km to radians for haversine metric
    eps_radians = params["eps_km"] / 6371.0  # Earth radius in km
    
    db = DBSCAN(
        eps=eps_radians,
        min_samples=params["min_samples"],
        metric="haversine"
    )
    
    # DBSCAN expects radians for haversine metric
    coords_rad = np.radians(coords)
    labels = db.fit_predict(coords_rad)
    
    clusters = {}
    noise = []
    
    for i, label in enumerate(labels):
        stop_id = stops[i]["id"]
        if label == -1:
            noise.append(stop_id)
        else:
            if label not in clusters:
                clusters[label] = []
            clusters[label].append(stop_id)
    
    return {
        "clusters": [
            {"cluster_id": int(k), "stop_ids": v}
            for k, v in clusters.items()
        ],
        "noise": noise
    }

if __name__ == "__main__":
    input_path = sys.argv[2] if len(sys.argv) > 2 else "/dev/stdin"
    with open(input_path, "r") as f:
        input_data = json.load(f)
    
    result = cluster_stops(input_data)
    print(json.dumps(result))
```

#### 4.2.4 RouteModule

**Purpose:** Optimize stop sequences within a batch using OR-Tools VRP solver.

**Endpoints:**

| Method | Path | Auth | Role | Description |
|--------|------|------|------|-------------|
| POST | /admin/routes/optimize/:batchId | Bearer | Admin | Trigger OR-Tools VRP optimization for a batch |
| GET | /rider/route/today | Bearer | Rider | Get today's assigned route with optimized stop sequence |
| PATCH | /rider/route/reorder | Bearer | Rider | Rider manually reorders stops |

**VRP optimization flow:**
1. Admin confirms a batch assignment and triggers route optimization.
2. Backend fetches all stops in the batch.
3. Backend calls Google Routes API (Compute Route Matrix) to get the distance/duration matrix between all stop pairs AND the hub (depot).
4. Backend calls the Python OR-Tools subprocess:

**Input JSON to `optimize.py`:**
```json
{
  "depot": {
    "latitude": 14.7960,
    "longitude": 121.0437,
    "label": "Bulacan Hub"
  },
  "stops": [
    {
      "id": "uuid-1",
      "latitude": 14.5995,
      "longitude": 120.9842,
      "type": "pickup",
      "contact_name": "Juan Dela Cruz"
    }
  ],
  "distance_matrix": [
    [0, 1200, 3400, 2100],
    [1200, 0, 2800, 1900],
    [3400, 2800, 0, 1500],
    [2100, 1900, 1500, 0]
  ],
  "duration_matrix": [
    [0, 600, 1800, 1200],
    [600, 0, 1500, 1000],
    [1800, 1500, 0, 800],
    [1200, 1000, 800, 0]
  ],
  "max_stops": 25
}
```

**Output JSON from `optimize.py`:**
```json
{
  "route": [
    {"index": 0, "stop_id": null, "type": "depot", "label": "Bulacan Hub"},
    {"index": 1, "stop_id": "uuid-3", "type": "pickup"},
    {"index": 2, "stop_id": "uuid-1", "type": "delivery"},
    {"index": 3, "stop_id": "uuid-7", "type": "pickup"},
    {"index": 4, "stop_id": null, "type": "depot", "label": "Bulacan Hub"}
  ],
  "total_distance_meters": 45200,
  "total_duration_seconds": 7200,
  "status": "optimal"
}
```

5. Backend updates `stops.route_sequence_index` for each stop in the batch.
6. Backend marks `batches.is_route_optimized = true`.
7. Backend sends FCM notification to the assigned rider: "Your route for [date] is ready. [N] stops."

**Python `optimize.py` implementation:**
```python
import json
import sys
from ortools.constraint_solver import routing_enums_pb2, pywrapcp

def optimize_route(input_data):
    stops = input_data["stops"]
    distance_matrix = input_data["distance_matrix"]
    duration_matrix = input_data["duration_matrix"]
    
    num_locations = len(distance_matrix)
    
    if num_locations <= 2:
        # Only depot + 1 stop, no optimization needed
        route = [{"index": 0, "stop_id": None, "type": "depot"}]
        if len(stops) > 0:
            route.append({"index": 1, "stop_id": stops[0]["id"], "type": stops[0]["type"]})
        route.append({"index": len(route), "stop_id": None, "type": "depot"})
        return {"route": route, "total_distance_meters": 0, "total_duration_seconds": 0, "status": "trivial"}
    
    manager = pywrapcp.RoutingIndexManager(num_locations, 1, 0)  # 1 vehicle, depot at index 0
    routing = pywrapcp.RoutingModel(manager)
    
    def distance_callback(from_index, to_index):
        from_node = manager.IndexToNode(from_index)
        to_node = manager.IndexToNode(to_index)
        return distance_matrix[from_node][to_node]
    
    transit_callback_index = routing.RegisterTransitCallback(distance_callback)
    routing.SetArcCostEvaluatorOfAllVehicles(transit_callback_index)
    
    search_parameters = pywrapcp.DefaultRoutingSearchParameters()
    search_parameters.first_solution_strategy = (
        routing_enums_pb2.FirstSolutionStrategy.PATH_CHEAPEST_ARC
    )
    search_parameters.local_search_metaheuristic = (
        routing_enums_pb2.LocalSearchMetaheuristic.GUIDED_LOCAL_SEARCH
    )
    search_parameters.time_limit.seconds = 10  # Max 10 seconds solve time
    
    solution = routing.SolveWithParameters(search_parameters)
    
    if not solution:
        return {"route": [], "total_distance_meters": 0, "total_duration_seconds": 0, "status": "no_solution"}
    
    route = []
    index = routing.Start(0)
    total_distance = 0
    total_duration = 0
    seq = 0
    
    while not routing.IsEnd(index):
        node = manager.IndexToNode(index)
        if node == 0:
            route.append({"index": seq, "stop_id": None, "type": "depot", "label": input_data["depot"]["label"]})
        else:
            stop = stops[node - 1]  # stops are 1-indexed in the matrix (0 is depot)
            route.append({"index": seq, "stop_id": stop["id"], "type": stop["type"]})
        
        next_index = solution.Value(routing.NextVar(index))
        next_node = manager.IndexToNode(next_index)
        total_distance += distance_matrix[node][next_node]
        total_duration += duration_matrix[node][next_node]
        index = next_index
        seq += 1
    
    # Add final depot
    route.append({"index": seq, "stop_id": None, "type": "depot", "label": input_data["depot"]["label"]})
    
    return {
        "route": route,
        "total_distance_meters": total_distance,
        "total_duration_seconds": total_duration,
        "status": "optimal"
    }

if __name__ == "__main__":
    input_path = sys.argv[2] if len(sys.argv) > 2 else "/dev/stdin"
    with open(input_path, "r") as f:
        input_data = json.load(f)
    
    result = optimize_route(input_data)
    print(json.dumps(result))
```

#### 4.2.5 StatusModule

**Purpose:** Enforce the 13-state delivery status machine with strict transition rules.

**The State Machine:**

```
order_placed → confirmed → batched → assigned → picked_up → in_transit
                                                                    │
                                              ┌─────────────────────┤
                                              ▼                     ▼
                                        arrived_at_hub        out_for_delivery
                                              │                     │
                                              └──────┬──────────────┤
                                                     ▼              ▼
                                               out_for_delivery   delivered
                                                     │
                                                     ├──→ delivered
                                                     ├──→ failed_attempt → rescheduled → (re-enters at batched)
                                                     │                  └→ returned_to_sender
                                                     └──→ failed_attempt (×3 auto) → returned_to_sender

order_placed → cancelled (member or admin, before pickup)
confirmed → cancelled (member or admin, before pickup)
```

**Valid transitions (implement as a lookup map):**

```typescript
// src/common/constants/status-transitions.ts

export const VALID_TRANSITIONS: Record<string, string[]> = {
  order_placed: ['confirmed', 'cancelled'],
  confirmed: ['batched', 'cancelled'],
  batched: ['assigned', 'cancelled'],
  assigned: ['picked_up', 'cancelled'],
  picked_up: ['in_transit'],
  in_transit: ['arrived_at_hub', 'out_for_delivery'],
  arrived_at_hub: ['out_for_delivery'],
  out_for_delivery: ['delivered', 'failed_attempt'],
  delivered: [],  // Terminal state
  failed_attempt: ['rescheduled', 'returned_to_sender'],
  rescheduled: ['batched'],  // Re-enters the pipeline
  returned_to_sender: [],  // Terminal state
  cancelled: [],  // Terminal state
};

// Roles allowed to trigger each transition
export const TRANSITION_PERMISSIONS: Record<string, string[]> = {
  'order_placed→confirmed': ['system'],
  'confirmed→batched': ['system'],
  'batched→assigned': ['admin'],
  'assigned→picked_up': ['rider'],
  'picked_up→in_transit': ['rider'],
  'in_transit→arrived_at_hub': ['rider'],
  'in_transit→out_for_delivery': ['rider'],
  'arrived_at_hub→out_for_delivery': ['rider'],
  'out_for_delivery→delivered': ['rider'],
  'out_for_delivery→failed_attempt': ['rider'],
  'failed_attempt→rescheduled': ['admin', 'system'],
  'failed_attempt→returned_to_sender': ['admin'],
  'rescheduled→batched': ['system'],
  'order_placed→cancelled': ['member', 'admin'],
  'confirmed→cancelled': ['member', 'admin'],
  'batched→cancelled': ['admin'],
  'assigned→cancelled': ['admin'],
};
```

**Auto-return-to-sender rule:** When `failed_attempt_count` reaches the value in `system_config.max_failed_attempts` (default: 3), the system automatically transitions to `returned_to_sender`. The admin is notified.

**Side effects on status change:**
- Every transition inserts a row into `order_status_history`.
- Every transition triggers an FCM notification to the relevant parties (see Notification Module).
- `out_for_delivery` activates GPS tracking for the assigned rider (see GPS Module).
- `delivered` triggers the POD requirement (order cannot reach `delivered` without a `proof_of_delivery` row).
- `failed_attempt` increments `orders.failed_attempt_count`.
- `rescheduled` creates a new delivery stop with `scheduled_date = next available date` and `is_priority = true`.

#### 4.2.6 GPSModule

**Purpose:** Stream rider GPS locations in real-time during Out for Delivery status.

**Architecture:** WebSocket gateway using NestJS `@WebSocketGateway()`.

**Flow:**
1. When a rider's batch enters "Out for Delivery" status, the Flutter app begins transmitting GPS coordinates every 10 seconds.
2. The rider's app connects to the WebSocket endpoint: `wss://api.renierexpress.com/gps`.
3. The rider sends location updates: `{ latitude, longitude, accuracy, heading, speed, timestamp }`.
4. The backend:
   a. Stores the location in `rider_locations` table.
   b. Broadcasts the location to a Supabase Realtime channel: `rider:{rider_id}:location`.
5. The Admin app and the Member app (for the specific booking) subscribe to this channel to render the rider's position on a map.
6. GPS tracking deactivates when all deliveries in the batch are completed or failed.

**WebSocket gateway:**
```typescript
@WebSocketGateway({ path: '/gps', cors: true })
export class GpsGateway implements OnGatewayConnection, OnGatewayDisconnect {
  
  @SubscribeMessage('location_update')
  async handleLocationUpdate(
    @MessageBody() data: LocationUpdateDto,
    @ConnectedSocket() client: Socket,
  ) {
    // 1. Validate JWT from handshake
    // 2. Verify rider role
    // 3. Verify rider has an active Out for Delivery batch
    // 4. Store in rider_locations table
    // 5. Broadcast to Supabase Realtime channel
  }
}
```

**Flutter location streaming (rider side):**
- Use `geolocator` package for GPS.
- Set `distanceFilter: 50` (meters) and `intervalDuration: 10000` (ms) to balance accuracy and battery.
- Queue location updates locally if WebSocket disconnects. Flush queue on reconnect.
- Stop streaming when the rider marks all stops as completed or closes the route.

**Flutter map rendering (admin/member side):**
- Subscribe to Supabase Realtime channel `rider:{rider_id}:location`.
- Render rider position as a moving marker on Google Maps widget.
- Show estimated arrival time based on remaining distance (simple distance/average speed calculation, not XGBoost).

#### 4.2.7 NotificationModule

**Purpose:** Dispatch FCM push notifications and store in-app notification records.

**Notification triggers:**

| Event | Recipients | Title | Body |
|-------|-----------|-------|------|
| New booking created | Admin | New Booking | "[sender_name] booked [reference_code]" |
| Order confirmed | Member (sender) | Booking Confirmed | "Your booking [reference_code] is confirmed for [date]" |
| Order batched | Member (sender) | Order Batched | "Your order [reference_code] has been grouped for delivery" |
| Batch assigned to rider | Rider | New Route Assignment | "You have [N] stops for [date]. View your route." |
| Order picked up | Member (sender) | Parcel Picked Up | "Your parcel [reference_code] has been picked up by [rider_name]" |
| Order in transit | Member (sender) | In Transit | "Your parcel [reference_code] is on its way" |
| Order out for delivery | Member (sender) | Out for Delivery | "Your parcel [reference_code] is out for delivery. Track your rider." |
| Order delivered | Member (sender) | Delivered | "Your parcel [reference_code] has been delivered" |
| Failed attempt | Member (sender), Admin | Delivery Failed | "Delivery of [reference_code] was unsuccessful. Rescheduling." |
| Rescheduled | Member (sender) | Rescheduled | "Your delivery [reference_code] has been rescheduled to [new_date]" |
| Returned to sender | Member (sender), Admin | Returned to Sender | "[reference_code] is being returned after [N] failed attempts" |
| Order cancelled | Member (sender), Admin | Cancelled | "Booking [reference_code] has been cancelled" |
| Rider declined intra-day | Admin | Rider Declined | "[rider_name] declined insertion of [reference_code]" |
| Intra-day insertion request | Rider | New Stop Request | "New stop added to your route. Accept or decline." |

**Admin persistent re-alerts:** If the Admin has unacknowledged new bookings or rider declines, the system re-sends the notification every 15 minutes until the Admin opens the notification or the event is resolved. Implement via a scheduled NestJS cron job (`@Cron('*/15 * * * *')`).

**FCM implementation:**
```typescript
// src/modules/notification/fcm.service.ts
import * as admin from 'firebase-admin';

@Injectable()
export class FcmService {
  constructor() {
    admin.initializeApp({
      credential: admin.credential.cert({
        projectId: process.env.FIREBASE_PROJECT_ID,
        clientEmail: process.env.FIREBASE_CLIENT_EMAIL,
        privateKey: process.env.FIREBASE_PRIVATE_KEY?.replace(/\\n/g, '\n'),
      }),
    });
  }

  async sendToUser(profileId: string, title: string, body: string, data?: Record<string, string>) {
    // 1. Fetch active device tokens for profileId
    // 2. Send multicast message to all tokens
    // 3. Handle token invalidation (remove stale tokens)
    // 4. Store notification in notifications table
  }
}
```

#### 4.2.8 UploadModule

**Purpose:** Proxy image uploads to Supabase Storage. The Flutter client uploads to the NestJS endpoint, which validates the file, writes it to the correct bucket, and returns the storage metadata needed by the app.

**Endpoints:**

| Method | Path | Auth | Role | Description |
|--------|------|------|------|-------------|
| POST | /upload/image | Bearer | Any | Upload an image file. Returns bucket, object path, and signed or public URL metadata. |
| POST | /upload/signature | Bearer | Rider | Upload an e-signature image. Returns bucket, object path, and signed URL metadata. |

**Buckets:**
- `dcph-ids` for DCPH ID uploads. Private bucket.
- `item-photos` for optional booking item photos. Private bucket by default.
- `pod-photos` for proof-of-delivery images. Private bucket.
- `signatures` for recipient e-signatures. Private bucket.

**Image compression rules (enforced server-side as validation, but primarily done client-side in Flutter):**
- Max dimensions: 1280×960 pixels
- Max file size: 500 KB
- Format: JPEG for photos, PNG for signatures
- Quality: 70% for JPEG uploads

**Supabase Storage configuration:**
```typescript
import { Injectable } from '@nestjs/common';
import { SupabaseService } from '../../supabase/supabase.service';

@Injectable()
export class UploadService {
  constructor(private readonly supabaseService: SupabaseService) {}

  async uploadImage(params: {
    bucket: 'dcph-ids' | 'item-photos' | 'pod-photos' | 'signatures';
    path: string;
    fileBuffer: Buffer;
    contentType: string;
  }) {
    const admin = this.supabaseService.getServiceRoleClient();

    const { error } = await admin.storage
      .from(params.bucket)
      .upload(params.path, params.fileBuffer, {
        contentType: params.contentType,
        upsert: false,
      });

    if (error) throw error;

    const signed = await admin.storage
      .from(params.bucket)
      .createSignedUrl(params.path, 60 * 60);

    return {
      bucket: params.bucket,
      path: params.path,
      signedUrl: signed.data?.signedUrl ?? null,
    };
  }
}
```

**Path conventions:**
- `dcph-ids/{profileId}/{timestamp}.jpg`
- `item-photos/{orderId}/{timestamp}.jpg`
- `pod-photos/{orderId}/{stopId}-{timestamp}.jpg`
- `signatures/{orderId}/{stopId}-{timestamp}.png`

#### 4.2.9 AnalyticsModule

**Purpose:** Aggregate data for the Admin analytics dashboard.

**Endpoints:**

| Method | Path | Auth | Role | Description |
|--------|------|------|------|-------------|
| GET | /admin/analytics/dashboard | Bearer | Admin | Returns all dashboard metrics |
| GET | /admin/analytics/rider/:id | Bearer | Admin | Returns metrics for a specific rider |

**Dashboard metrics:**
- Daily/weekly/monthly order counts (with trend comparison)
- Completion rate: `delivered / (delivered + failed + returned)` as percentage
- Average deliveries per rider per day
- Rider performance table: name, completed, failed, on-time rate, earnings
- Batch efficiency: average stops per batch, average batches per day
- AI data collection progress: `count(ai_training_data) / threshold` as percentage bar (shown during cold-start)
- Demand forecast chart: Prophet forecast for next 30 days (active after training threshold met, shows cold-start message before then)
- Historical demand patterns: peak days, weekly rhythm, volume trends (active after training threshold met)
- Daily capacity management: calendar view with confirmed orders vs capacity limit per date, tap-to-override
- AI model status: current phase (cold-start or active), last retrain date, Prophet MAPE, XGBoost MAE, manual retrain button

#### 4.2.10 AIModule

**Purpose:** Demand forecasting via Prophet (admin-facing capacity planning and operational analytics) and delivery time estimation via XGBoost (member-facing ETA). Includes training pipelines, model inference, cold-start fallback logic, and manual retraining.

**Endpoints:**

| Method | Path | Auth | Role | Description |
|--------|------|------|------|-------------|
| GET | /ai/capacity/:date | Bearer | Member, Admin | Returns available capacity for a date. Checks `daily_capacity_overrides` for a date-specific limit, otherwise uses `system_config.daily_capacity_limit`. Returns the limit minus confirmed order count. Prophet is NOT involved in this endpoint. |
| GET | /ai/eta/:orderId | Bearer | Member | Returns estimated delivery window. If XGBoost is active, returns model prediction. During cold-start, returns `system_config.default_delivery_window_minutes`. |
| GET | /admin/ai/status | Bearer | Admin | Returns AI component status: data collection count, thresholds, current phase (cold-start or active), model accuracy metrics (MAPE for Prophet, MAE for XGBoost), last retrain date. |
| POST | /admin/ai/retrain | Bearer | Admin | Triggers manual retraining of both Prophet and XGBoost models. Returns training results including updated accuracy metrics. |
| GET | /admin/ai/forecast-chart | Bearer | Admin | Returns Prophet forecast data for the admin dashboard chart (next 30 days of projected daily demand with confidence intervals). During cold-start, returns null. |
| GET | /admin/ai/demand-patterns | Bearer | Admin | Returns historical demand pattern analysis: peak days, weekly rhythm, volume trends. During cold-start, returns null. |
| PUT | /admin/capacity/:date | Bearer | Admin | Sets or updates a date-specific capacity override in `daily_capacity_overrides`. Accepts `{ capacity_limit: number, reason?: string }`. |
| DELETE | /admin/capacity/:date | Bearer | Admin | Removes a date-specific capacity override, reverting to the default daily limit. |

**Cold-start behavior:**
- On each `/ai/eta/:orderId` call, the service checks `system_config.ai_xgboost_enabled`.
- If XGBoost is not yet enabled (insufficient data), the service returns the static default along with a `source: "rule_based"` flag.
- If the model is enabled, the service calls the Python inference script and returns model output along with `source: "model"` and confidence metadata.
- The `/ai/capacity/:date` endpoint does NOT depend on Prophet. It always uses the deterministic confirmed-order-count vs capacity-limit check, regardless of cold-start state.

**Capacity endpoint behavior:**
- Always: Check `daily_capacity_overrides` for the target date. If a row exists, use its `capacity_limit`. Otherwise use `system_config.daily_capacity_limit`. Run `SELECT COUNT(*) FROM orders WHERE preferred_delivery_date = :date AND current_status NOT IN ('cancelled', 'returned_to_sender')`. Subtract from the applicable limit. Return remaining capacity with `{ remaining: N, limit: L, source: "config" }`.

**ETA endpoint behavior:**
- Cold-start: Return `{ estimated_minutes: 60, source: "rule_based", confidence: null }`.
- Active: Call XGBoost inference with order features (distance, time of day, day of week, area cluster, batch size, stop sequence position). Return `{ estimated_minutes: N, source: "model", confidence: mae_value }`.

**Retraining flow:**
1. Admin triggers `POST /admin/ai/retrain`.
2. Backend checks data sufficiency: `COUNT(ai_training_data)` against configured thresholds.
3. For Prophet: Backend queries aggregated daily booking counts from `ai_training_data`, writes to temp JSON, calls `python3 forecast.py --mode train --input /tmp/prophet_input.json`. The script trains the model and saves it to `python/models/prophet_model.json`. Returns MAPE.
4. For XGBoost: Backend queries delivery-level feature rows from `ai_training_data` (only rows where `actual_delivery_duration_minutes IS NOT NULL`), writes to temp JSON, calls `python3 estimate.py --mode train --input /tmp/xgboost_input.json`. The script trains the model and saves it to `python/models/xgboost_model.json`. Returns MAE and percentage within 30-minute margin.
5. Backend updates `system_config`: sets `ai_prophet_enabled` / `ai_xgboost_enabled` to `true`, stores accuracy metrics, updates `ai_last_retrain_date`.
6. If data is insufficient, the endpoint returns a status indicating how much more data is needed without triggering training.

**Python `forecast.py` implementation:**
```python
import json
import sys
import pandas as pd
from prophet import Prophet
from sklearn.metrics import mean_absolute_percentage_error
import joblib

def train_prophet(input_data):
    df = pd.DataFrame(input_data["daily_bookings"])
    df.columns = ["ds", "y"]
    df["ds"] = pd.to_datetime(df["ds"])
    
    model = Prophet(
        yearly_seasonality=False,
        weekly_seasonality=True,
        daily_seasonality=False,
        changepoint_prior_scale=0.05
    )
    model.fit(df)
    
    # Cross-validation for MAPE
    train_size = int(len(df) * 0.8)
    train_df = df.iloc[:train_size]
    test_df = df.iloc[train_size:]
    
    eval_model = Prophet(
        yearly_seasonality=False,
        weekly_seasonality=True,
        daily_seasonality=False,
        changepoint_prior_scale=0.05
    )
    eval_model.fit(train_df)
    future = eval_model.make_future_dataframe(periods=len(test_df))
    forecast = eval_model.predict(future)
    
    predicted = forecast.iloc[train_size:]["yhat"].values
    actual = test_df["y"].values
    mape = float(mean_absolute_percentage_error(actual, predicted)) * 100
    
    # Save the full model
    model_path = input_data.get("model_path", "models/prophet_model.json")
    with open(model_path, "w") as f:
        json.dump({"status": "trained"}, f)
    joblib.dump(model, model_path.replace(".json", ".pkl"))
    
    return {"status": "trained", "mape": round(mape, 2), "training_rows": len(df)}

def predict_prophet(input_data):
    model_path = input_data.get("model_path", "models/prophet_model.pkl")
    model = joblib.load(model_path)
    
    periods = input_data.get("periods", 30)
    future = model.make_future_dataframe(periods=periods)
    forecast = model.predict(future)
    
    result = forecast[["ds", "yhat", "yhat_lower", "yhat_upper"]].tail(periods)
    result["ds"] = result["ds"].dt.strftime("%Y-%m-%d")
    
    return {
        "forecast": result.to_dict(orient="records"),
        "status": "predicted"
    }

if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "predict"
    input_path = sys.argv[3] if len(sys.argv) > 3 else "/dev/stdin"
    
    with open(input_path, "r") as f:
        input_data = json.load(f)
    
    if mode == "--mode":
        mode = sys.argv[2]
    
    if mode == "train":
        result = train_prophet(input_data)
    else:
        result = predict_prophet(input_data)
    
    print(json.dumps(result))
```

**Python `estimate.py` implementation:**
```python
import json
import sys
import pandas as pd
import numpy as np
from xgboost import XGBRegressor
from sklearn.metrics import mean_absolute_error
import joblib

def train_xgboost(input_data):
    df = pd.DataFrame(input_data["deliveries"])
    
    feature_cols = ["distance_km", "day_of_week", "hour_of_day",
                    "area_cluster", "batch_size", "stop_sequence_position"]
    target_col = "actual_delivery_duration_minutes"
    
    df = df.dropna(subset=[target_col])
    X = df[feature_cols].fillna(0)
    y = df[target_col]
    
    # Train/test split
    train_size = int(len(df) * 0.8)
    X_train, X_test = X.iloc[:train_size], X.iloc[train_size:]
    y_train, y_test = y.iloc[:train_size], y.iloc[train_size:]
    
    model = XGBRegressor(
        n_estimators=100,
        max_depth=6,
        learning_rate=0.1,
        random_state=42
    )
    model.fit(X_train, y_train)
    
    # Evaluate
    predictions = model.predict(X_test)
    mae = float(mean_absolute_error(y_test, predictions))
    within_30 = float(np.mean(np.abs(predictions - y_test) <= 30)) * 100
    
    # Save model
    model_path = input_data.get("model_path", "models/xgboost_model.pkl")
    joblib.dump(model, model_path)
    
    return {
        "status": "trained",
        "mae": round(mae, 2),
        "within_30_min_pct": round(within_30, 2),
        "training_rows": len(df)
    }

def predict_xgboost(input_data):
    model_path = input_data.get("model_path", "models/xgboost_model.pkl")
    model = joblib.load(model_path)
    
    features = input_data["features"]
    X = pd.DataFrame([features])
    
    prediction = float(model.predict(X)[0])
    
    return {
        "estimated_minutes": round(prediction),
        "status": "predicted"
    }

if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "predict"
    input_path = sys.argv[3] if len(sys.argv) > 3 else "/dev/stdin"
    
    with open(input_path, "r") as f:
        input_data = json.load(f)
    
    if mode == "--mode":
        mode = sys.argv[2]
    
    if mode == "train":
        result = train_xgboost(input_data)
    else:
        result = predict_xgboost(input_data)
    
    print(json.dumps(result))
```

**Do NOT implement:** Automated retraining pipeline or scheduled cron jobs. Retraining is manual via the admin endpoint.

---

## 5. FLUTTER MOBILE APPLICATION

### 5.1 Project Structure

```
lib/
├── main.dart
├── app.dart                          # MaterialApp, routing, theme
├── config/
│   ├── supabase_config.dart
│   ├── api_config.dart               # Base URL, timeouts
│   ├── maps_config.dart              # Google Maps API key
│   └── theme.dart
├── models/                           # Data classes (freezed or manual)
│   ├── user.dart
│   ├── order.dart
│   ├── stop.dart
│   ├── batch.dart
│   ├── route.dart
│   ├── pod.dart
│   ├── notification.dart
│   └── rider_location.dart
├── services/                         # API and external service wrappers
│   ├── auth_service.dart             # Supabase Auth
│   ├── api_service.dart              # HTTP client (Dio) for NestJS backend
│   ├── notification_service.dart     # FCM initialization and token management
│   ├── location_service.dart         # GPS streaming for riders
│   ├── image_service.dart            # Camera, compression, upload
│   └── cache_service.dart            # Hive offline caching
├── providers/                        # State management (Riverpod recommended)
│   ├── auth_provider.dart
│   ├── booking_provider.dart
│   ├── batch_provider.dart
│   ├── route_provider.dart
│   ├── notification_provider.dart
│   └── gps_provider.dart
├── screens/
│   ├── auth/
│   │   ├── login_screen.dart
│   │   ├── register_screen.dart
│   │   ├── invite_register_screen.dart
│   │   └── pending_approval_screen.dart
│   ├── member/
│   │   ├── member_home_screen.dart
│   │   ├── booking/
│   │   │   ├── create_booking_screen.dart
│   │   │   ├── booking_list_screen.dart
│   │   │   ├── booking_detail_screen.dart
│   │   │   └── address_picker_screen.dart   # Google Places Autocomplete + map pin
│   │   ├── tracking/
│   │   │   └── live_tracking_screen.dart     # Map with rider GPS marker
│   │   └── profile/
│   │       ├── profile_screen.dart
│   │       └── address_book_screen.dart
│   ├── rider/
│   │   ├── rider_home_screen.dart
│   │   ├── route/
│   │   │   ├── daily_route_screen.dart       # Ordered stop list + map
│   │   │   ├── stop_detail_screen.dart
│   │   │   └── route_map_screen.dart         # Full route on map
│   │   ├── execution/
│   │   │   ├── pickup_confirm_screen.dart    # Confirm item receipt
│   │   │   ├── delivery_pod_screen.dart      # Photo + signature + remarks
│   │   │   └── failed_attempt_screen.dart    # Mark failed with reason
│   │   ├── earnings/
│   │   │   └── earnings_screen.dart          # Running total + history
│   │   └── insertion/
│   │       └── insertion_request_screen.dart  # Accept/decline intra-day
│   ├── admin/
│   │   ├── admin_home_screen.dart
│   │   ├── members/
│   │   │   ├── pending_members_screen.dart
│   │   │   ├── member_detail_screen.dart
│   │   │   └── invite_link_screen.dart
│   │   ├── batches/
│   │   │   ├── batch_overview_screen.dart     # Day's batches on map
│   │   │   ├── batch_detail_screen.dart       # Stops list + rider assignment
│   │   │   ├── batch_edit_screen.dart         # Split, merge, move stops
│   │   │   └── unassigned_stops_screen.dart   # DBSCAN noise points
│   │   ├── riders/
│   │   │   ├── rider_list_screen.dart
│   │   │   ├── rider_zones_screen.dart
│   │   │   └── rider_performance_screen.dart
│   │   ├── orders/
│   │   │   ├── all_orders_screen.dart
│   │   │   └── order_detail_screen.dart
│   │   ├── analytics/
│   │   │   └── dashboard_screen.dart
│   │   ├── ai/
│   │   │   └── ai_dashboard_screen.dart      # Model status, accuracy, retrain, forecast chart, demand patterns
│   │   ├── capacity/
│   │   │   └── capacity_management_screen.dart # Daily capacity overrides calendar view
│   │   └── config/
│   │       └── system_config_screen.dart
│   └── common/
│       ├── notifications_screen.dart
│       └── splash_screen.dart
├── widgets/                          # Reusable UI components
│   ├── map_widget.dart
│   ├── stop_card.dart
│   ├── status_badge.dart
│   ├── signature_pad_widget.dart
│   ├── photo_capture_widget.dart
│   ├── address_autocomplete_field.dart
│   ├── date_picker_with_capacity.dart
│   └── loading_overlay.dart
└── utils/
    ├── formatters.dart               # Date, currency, reference code formatting
    ├── validators.dart               # Form validation
    └── constants.dart
```

### 5.2 Role-Based Navigation

The app uses a single entry point. After authentication, the app checks `profiles.role` and `profiles.registration_status` to route to the correct home screen.

```dart
// Routing logic in app.dart
if (!isAuthenticated) → LoginScreen
else if (profile.registrationStatus == 'pending') → PendingApprovalScreen
else if (profile.registrationStatus == 'rejected') → RejectedScreen
else if (profile.role == 'admin') → AdminHomeScreen
else if (profile.role == 'rider') → RiderHomeScreen
else → MemberHomeScreen  // role == 'member'
```

### 5.3 Key Screen Specifications

#### 5.3.1 Create Booking Screen (Member)

**Fields:**
1. Pickup address (Google Places Autocomplete with map confirmation)
2. Dropoff address (Google Places Autocomplete with map confirmation)
3. Recipient name (text input)
4. Recipient contact number (text input, PH format validation)
5. Recipient (optional: search registered members for autofill)
6. Item description (text input)
7. Item photo (optional, camera or gallery)
8. Preferred pickup date (date picker, minimum: tomorrow, except for the separate same-day pickup request path)
9. Preferred delivery date (date picker, minimum: pickup date)
10. Time window preference (dropdown: Morning, Afternoon, Evening, or No Preference)

**Date picker behavior:** The date picker calls `GET /ai/capacity/:date` for each visible date. Dates where capacity is exhausted are shown as unavailable (greyed out). Capacity is determined by comparing confirmed order counts against the applicable daily capacity limit (date-specific override if set, otherwise the default from system configuration). This is a deterministic check independent of Prophet.

**Same-day pickup UX behavior:**
1. The booking form should show same-day pickup only as a secondary request option and only when the system detects a rider within 30 minutes of the pickup location.
2. The member-facing copy must make it clear that same-day pickup is subject to manual rider approval and route fit. It is not a guarantee.
3. Recommended wording is equivalent to:
   - Action: `Request Same-Day Pickup`
   - Helper text: `Available because a rider is currently nearby. Final confirmation depends on rider approval and route availability.`
4. If same-day pickup is unavailable, declined, or times out, the fallback is a normal booking with pickup date set to tomorrow or later.

**Address picker behavior:**
1. User types in the text field. After 3 characters and a 300ms debounce, the app calls Google Places Autocomplete API.
2. User selects a suggestion. The app shows the location on a map with a draggable pin.
3. User confirms the pin position. The app stores the formatted address, latitude, and longitude.
4. If the user has saved addresses, show them as quick-select chips above the input field.

#### 5.3.2 Daily Route Screen (Rider)

**Layout:**
- Top: Map showing all stops as numbered markers, connected by polylines (route path from Google Directions API).
- Bottom: Scrollable list of stops in optimized sequence order.

**Each stop card shows:**
- Sequence number (1, 2, 3, ...)
- Stop type badge: "PICKUP" (blue) or "DELIVERY" (green)
- Contact name
- Address (truncated, tap to expand)
- Time window preference (if set): "Morning", "Afternoon", "Evening"
- Priority badge (if rescheduled stop)
- Status: Pending, Completed, Failed

**Rider actions per stop:**
- Tap to open Stop Detail screen with full info, map navigation button (opens Google Maps for turn-by-turn), and action buttons.
- At a pickup stop: "Confirm Pickup" button → opens Pickup Confirm screen (verify item description, optional photo).
- At a delivery stop: "Deliver" button → opens POD screen (camera, signature pad, remarks, paid/unpaid toggle).
- At any stop: "Failed" button → opens Failed Attempt screen (select reason, add remarks).
- At any stop: "Notify Recipient via Text" button → opens the device's native messaging app with the recipient's phone number in the "to" field and a pre-filled message body containing the delivery status and reference code. The rider reviews and sends manually. This is not automated SMS. Implementation uses Flutter's `url_launcher` package with the `sms:` URI scheme.

**Drag to reorder:** Rider can long-press and drag stop cards to rearrange the sequence. The reorder is saved locally and synced to the backend via `PATCH /rider/route/reorder`.

**Offline behavior:** The route list, stop details, and contact info are cached in Hive on assignment. If the rider loses connectivity, the list is still viewable. Status updates queue locally and sync when connectivity is restored.

#### 5.3.3 POD Screen (Rider)

**Layout:**
1. Photo capture: Camera viewfinder with capture button. Photo is compressed to 1280×960 at 70% JPEG quality before upload.
2. Signature pad: Full-width canvas for the recipient's digital signature. Export as PNG.
3. Remarks: Text input (pre-filled with "Delivered" but editable).
4. Payment status: Toggle between "Paid" and "Unpaid" (refers to the 100 PHP shipping fee).
5. Submit button: Uploads photo and signature to Supabase Storage, creates `proof_of_delivery` row with storage object paths, and transitions order status to `delivered`.

**Validation:** Photo, signature, and payment status are required. Remarks are optional. The submit button is disabled until the required inputs are provided.

#### 5.3.4 Batch Overview Screen (Admin)

**Layout:**
- Top: Date selector (default: today).
- Middle: Map showing all batches as colored cluster polygons, with each stop as a dot colored by cluster.
- Bottom: Scrollable list of batches.

**Each batch card shows:**
- Batch ID and cluster label
- Stop count
- Assigned rider (or "Unassigned")
- Hub (Bulacan or Makati)
- Status: Generated, Confirmed, Route Optimized

**Admin actions:**
- Tap a batch to open Batch Detail (list of stops, map, rider assignment dropdown).
- "Generate Batches" button: Triggers DBSCAN for the selected date. Shows loading spinner. Replaces existing unconfirmed batches.
- "Confirm All" button: Confirms all batch assignments and triggers route optimization for each.

#### 5.3.5 Admin Dashboard (Analytics)

**Widgets:**
1. Today's summary card: Orders today, completed, in transit, failed.
2. Weekly trend chart: Line chart of daily order volume for the past 7 days.
3. Rider leaderboard: Table of riders ranked by completed deliveries this week.
4. Completion rate gauge: Circular percentage indicator.
5. AI status card: Shows current model phase. During cold-start: "Collecting Data. [N]/[threshold] records. [X]% complete." with progress bar. After activation: "Models Active. Prophet MAPE: [X]%. XGBoost MAE: [X] min. Last retrained: [date]." with a "Retrain Now" button.
6. Demand forecast chart: During cold-start, shows empty chart with "Forecast available after [threshold] days of data" message. After Prophet activation, shows a line chart of forecasted daily demand for the next 30 days with confidence intervals.
7. Historical demand patterns: During cold-start, unavailable. After Prophet activation, shows peak days, weekly rhythm analysis, and volume trend over time.
8. Daily capacity management: Shows a calendar-style view of the next 14 days. Each day shows the default capacity limit and any date-specific override. The Admin can tap a date to set or adjust its capacity limit. Displays confirmed order count vs capacity limit for each date.

---

## 6. ENVIRONMENT VARIABLES

### 6.1 NestJS Backend (.env)

```
# Supabase
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=eyJ...
SUPABASE_SERVICE_ROLE_KEY=eyJ...

# Google Maps Platform
GOOGLE_MAPS_API_KEY=AIza...

# Firebase (FCM)
FIREBASE_PROJECT_ID=renier-express
FIREBASE_CLIENT_EMAIL=firebase-adminsdk@renier-express.iam.gserviceaccount.com
FIREBASE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"

# Supabase Storage
SUPABASE_STORAGE_DCPH_BUCKET=dcph-ids
SUPABASE_STORAGE_ITEM_BUCKET=item-photos
SUPABASE_STORAGE_POD_BUCKET=pod-photos
SUPABASE_STORAGE_SIGNATURE_BUCKET=signatures
SUPABASE_STORAGE_SIGNED_URL_TTL_SECONDS=3600

# App Config
PORT=3000
NODE_ENV=production
API_BASE_URL=https://api.renierexpress.com
PYTHON_PATH=/opt/venv/bin/python3

# Hub Coordinates (used for hub assignment)
BULACAN_HUB_LAT=14.7960
BULACAN_HUB_LNG=121.0437
MAKATI_HUB_LAT=14.5547
MAKATI_HUB_LNG=121.0244
```

### 6.2 Flutter App

```dart
// lib/config/api_config.dart
class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000',
  );
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String googleMapsKey = String.fromEnvironment('GOOGLE_MAPS_KEY');
}
```

Build with: `flutter build apk --dart-define=API_BASE_URL=https://api.renierexpress.com --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... --dart-define=GOOGLE_MAPS_KEY=...`

---

## 7. DEPLOYMENT

### 7.1 Railway Configuration

**Service 1: NestJS Backend**

- Runtime: Docker (custom Dockerfile with Node + Python)
- Start command: `node dist/main.js`
- Port: 3000
- Health check: `GET /health` returns `{ status: "ok" }`
- Environment variables: All from Section 6.1

**Railway project structure:**
```
railway.toml (or configure via dashboard)
├── Service: api (NestJS + Python)
│   ├── Source: GitHub repo
│   ├── Dockerfile: ./Dockerfile
│   ├── Port: 3000
│   └── Custom domain: api.renierexpress.com
```

### 7.2 Supabase Configuration

1. Create a Supabase project at supabase.com.
2. Run the SQL schema from Section 3.1 in the SQL Editor.
3. Enable RLS on all tables.
4. Create RLS policies from Section 3.2.
5. Configure Auth: enable email/password provider. Disable email confirmation (admin approval replaces it).
6. Set custom JWT claims for user role: create a Supabase Database Function that adds `role` to the JWT on login:

```sql
CREATE OR REPLACE FUNCTION public.custom_access_token_hook(event jsonb)
RETURNS jsonb AS $$
DECLARE
  user_role text;
BEGIN
  SELECT role INTO user_role FROM public.profiles WHERE auth_id = (event->>'user_id')::uuid;
  
  IF user_role IS NOT NULL THEN
    event := jsonb_set(event, '{claims,user_role}', to_jsonb(user_role));
  END IF;
  
  RETURN event;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
```

7. Enable Realtime on `rider_locations` and `notifications` tables.

### 7.3 Firebase Configuration

1. Create a Firebase project.
2. Enable Cloud Messaging.
3. Download the service account JSON for the NestJS backend.
4. Add `google-services.json` (Android) and `GoogleService-Info.plist` (iOS) to the Flutter project.
5. Configure APNs for iOS push (requires Apple Developer account).

### 7.4 Supabase Storage Configuration

1. Upgrade the Supabase project to the Pro tier so the platform includes the required 100 GB storage allocation.
2. Create these buckets: `dcph-ids`, `item-photos`, `pod-photos`, `signatures`.
3. Set `dcph-ids`, `pod-photos`, and `signatures` as private buckets. Keep `item-photos` private unless a later requirement needs public access.
4. Use signed URLs for read access from the mobile app and keep uploads routed through the NestJS backend using the `service_role` key.
5. Enforce file validation in the backend: max 1280×960 for photos, 500 KB max upload size, JPEG for photos, PNG for signatures.

### 7.5 Google Maps Platform Configuration

1. Create a Google Cloud project.
2. Enable: Geocoding API, Places API (New), Routes API, Maps SDK for Android, Maps SDK for iOS.
3. Create an API key. Restrict it to your app's package name (Android) and bundle ID (iOS).
4. Set daily quota limits on each API to prevent unexpected charges.

---

## 8. DEVELOPMENT WORKFLOW

### 8.1 GitHub Flow

- `main` branch is always deployable. Railway auto-deploys from `main`.
- Feature branches: `feature/booking-module`, `feature/rider-route-screen`, etc.
- Pull requests required for all merges to `main`.
- No direct pushes to `main`.

### 8.2 API-First Development

1. Backend developer defines endpoint contracts (path, method, request DTO, response DTO) and pushes stubs.
2. Flutter developers build screens against the stubs using mock data.
3. Backend developer implements the actual logic.
4. Integration testing connects the real endpoints.

### 8.3 Testing Strategy

- **Backend:** Jest unit tests for the status state machine (`status-transitions.spec.ts`) and booking validation logic. Minimum requirement: all 13 status transitions tested with valid and invalid inputs.
- **Flutter:** Manual testing across all screens by role. Create a test script that exercises the full booking-to-delivery lifecycle.
- **Integration:** One end-to-end test per user journey:
  1. Member registers → Admin approves → Member books → Admin generates batches → Admin assigns rider → Rider picks up → Rider delivers with POD → Member sees "Delivered" status.
  2. Rider marks "Failed Attempt" → System reschedules → Repeat ×3 → Auto return to sender.

---

## 9. REFERENCE CODE GENERATION

```typescript
// src/common/utils/reference-code.ts
export async function generateReferenceCode(supabase: SupabaseClient, date: Date): Promise<string> {
  const dateStr = date.toISOString().slice(0, 10).replace(/-/g, '');
  const prefix = `RE-${dateStr}-`;
  
  // Get the count of orders created today
  const { count } = await supabase
    .from('orders')
    .select('*', { count: 'exact', head: true })
    .gte('created_at', date.toISOString().slice(0, 10))
    .lt('created_at', new Date(date.getTime() + 86400000).toISOString().slice(0, 10));
  
  const sequence = String((count || 0) + 1).padStart(4, '0');
  return `${prefix}${sequence}`;
}
// Output example: "RE-20260422-0001"
```

---

## 10. CRITICAL CONSTRAINTS AND EDGE CASES

1. **Single-order batches are not permitted.** If DBSCAN produces a cluster with only 1 stop, fold it into the nearest cluster or flag as noise for manual admin assignment.

2. **Pickup and delivery stops for the same order are on different days.** A booking creates TWO stops: one for pickup (sender's address, pickup date) and one for delivery (recipient's address, delivery date). These stops enter the DBSCAN pool on their respective dates and may end up in different batches assigned to different riders.

3. **Mixed batches.** A single batch can contain both pickup stops and delivery stops from different orders, as long as they are geographically proximate and scheduled for the same day.

4. **Hub assignment is based on DROPOFF coordinates, not pickup.** The hub determines where the parcel is staged between pickup and delivery.

5. **Rider route starts and ends at the hub (depot).** The VRP solver treats the hub as the depot. The rider departs from the hub, visits all stops, and returns to the hub.

6. **The 30-minute intra-day insertion check** is performed by running OR-Tools with the new stop inserted and comparing the total route duration against the original. If delta > 30 minutes, reject.

7. **Failed attempt count persists across reschedules.** If an order fails on the first attempt, is rescheduled, and fails again, that is 2 failed attempts. The counter does not reset.

8. **GPS tracking is PER RIDER, not per order.** When the admin or member views GPS tracking, they see the rider's current position. Multiple orders in the same batch share the same rider GPS stream.

9. **Addresses are denormalized into the orders table at booking time.** If a member updates their address book later, existing orders are not affected. This is intentional for audit integrity.

10. **The daily cutoff time is when DBSCAN runs, not when bookings close.** Members can still submit bookings after the cutoff, but those bookings go into the next day's batch pool. Intra-day insertions are the exception.

---

## 11. WHAT NOT TO BUILD (EXPLICIT EXCLUSIONS)

- No web frontend of any kind.
- No payment gateway, Stripe, PayMongo, GCash, or any payment processing.
- No hub inventory management (physical parcel tracking within the warehouse).
- No insurance, claims, or liability tracking.
- No automated member verification against any external API.
- No automated ML model retraining pipeline. Retraining is manual via admin endpoint.
- No SMS gateway integration (removed per panel directive).
- No multi-operator/multi-tenant support. This system is for Renier Express only.
- No Buyer/guest role. All users must be registered DCPH members.
- No real-time rider tracking outside of "Out for Delivery" status.

---

## END OF DOCUMENT

This specification covers the complete system. Implement it module by module, starting with AuthModule and the database schema, then BookingModule, then BatchModule + RouteModule (with Python scripts), then StatusModule, then AIModule (with Prophet and XGBoost Python scripts), then the Flutter screens by role. The NotificationModule and GPSModule can be wired in parallel once the core pipeline works.

If any ambiguity exists in this document, resolve it by referring to the operational workflows document (`Renier_Express_Operational_Workflows_v3.md`) and the master context file (`RenierExpress_Master_Context_v6.md`). If those conflict with this document, this document takes precedence.
