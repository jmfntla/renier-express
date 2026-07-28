# 01 — Start Here: The Big Picture

You built Renier Express. Right now it runs in two pieces:

1. **The mobile app** (Flutter) — what the admin, members, and riders install on
   their Android phones.
2. **The backend** (NestJS + Python) — the "brain" that runs on a server. It
   holds the database, decides batches and routes, sends notifications, and
   answers every request the app makes.

Today the backend's data lives in **Supabase** (a hosted database service) and
the backend itself only runs on your own computer. To launch publicly, two
things have to change:

- The **backend must run on the internet, 24/7**, on infrastructure that won't
  fall over — that's what "deploying to the cloud" means.
- The **app must be installable by strangers** — that's what the Google Play
  Store is for.

You also decided to **leave Supabase** and use one cloud provider for
everything. That's a good call at this stage: one bill, one dashboard, one
account to secure, and no dependency on a second company.

---

## The five jobs your backend needs from a cloud

Everything in the deployment plan maps to one of these five jobs. When the
documents mention a Google product name, this is what it's replacing:

| Job | What it means | Today (Supabase / local) | After migration (Google Cloud) |
|---|---|---|---|
| **Compute** | A machine that runs your NestJS code all day | Your laptop | **Cloud Run** |
| **Database** | Where orders, users, batches are stored | Supabase Postgres | **Cloud SQL (PostgreSQL)** |
| **File storage** | POD photos, signatures, avatars, DCPH IDs | Supabase Storage | **Cloud Storage (GCS)** |
| **Login system** | Accounts, passwords, password resets | Supabase Auth | **Firebase Authentication** |
| **Live updates** | Screens refreshing when an order changes | Supabase Realtime | **Socket.IO** (built into your own backend) |

One piece doesn't move at all: **push notifications already use Firebase Cloud
Messaging (FCM)** — which is Google. You are already partly on Google Cloud
without knowing it. That's one of the main reasons Google wins the comparison
in the next document.

---

## Words you'll keep seeing (plain-language glossary)

- **Cloud provider** — a company renting computers by the second. The big
  three: Amazon (AWS), Microsoft (Azure), Google (GCP).
- **Region** — the physical city where your rented computers live. You'll use
  **Singapore**, the closest to the Philippines (roughly 30–50 ms away — fast
  enough that nobody will notice).
- **Container / Docker image** — your backend, frozen into a self-contained
  package (code + Node.js + Python + the ML libraries) that runs identically
  anywhere. This is what actually gets shipped to the cloud.
- **Cloud Run** — Google's service that runs containers and — crucially —
  **scales to zero**: when nobody is using the app at 3 AM, you pay nothing
  for compute. When a booking comes in, it wakes up in about a second.
- **Cloud SQL** — Google's managed PostgreSQL. Same database engine Supabase
  uses, so your data moves over cleanly. This is the one piece that costs
  money even when idle (a database can't scale to zero — it holds your data).
- **Staging vs Production** — two copies of everything. *Staging* is the
  dress-rehearsal copy where changes are tested. *Production* is the real one
  users touch. You never test on production.
- **CI/CD** — robots (GitHub Actions) that automatically test and ship your
  code whenever it changes, so deploys are a button-press, not a ritual.
- **AAB** — Android App Bundle, the file format you upload to the Play Store
  (replaces the APK you've been sharing by hand).
- **Closed testing** — Google requires new individual developer accounts to
  run a private test with **at least 12 testers, continuously for 14 days**,
  before an app can go fully public. Your DCPH community makes this easy.

---

## What "launched" looks like when this plan is done

- The backend runs on Cloud Run in Singapore, automatically restarted if it
  crashes, automatically scaled if traffic spikes, with the database backed up
  every night.
- You open the **Google Play Console** and see install counts, crash reports,
  and reviews.
- A member in Manila downloads "Renier Express" from the Play Store, registers
  with their DCPH ID, books a delivery, and the whole pipeline —
  booking → batching → routing → rider → POD — runs on infrastructure that
  isn't your laptop.
- A code change you approve lands on staging automatically, and on production
  with one click.
- The monthly bill is roughly the price of two Jollibee family meals
  (see [03-accounts-and-costs.md](03-accounts-and-costs.md)).

## What this plan deliberately does NOT include

- **iOS / App Store** — your paper scopes Android only. (The good news:
  Flutter means an iOS version later is mostly a publishing exercise, plus a
  Mac and Apple's $99/year fee.)
- **SMS to buyers** — you ruled this stays manual (cost).
- **Payments in the app** — out of scope per your paper; keep it that way for
  launch. Adding payments later triggers a much heavier Play Store review.

➡ Next: [02-choosing-the-cloud.md](02-choosing-the-cloud.md) — why Google
Cloud beats AWS and Azure *for this specific app*.
