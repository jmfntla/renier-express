# 02 — Choosing the Cloud: AWS vs Azure vs Google Cloud

**Verdict up front: Google Cloud Platform (GCP).** Not because it's "the best
cloud" in general — all three are excellent — but because it's the best cloud
*for this app, this budget, and this launch path*. Here's the honest
comparison.

---

## What your app actually needs (the scorecard criteria)

1. Run a **container** (NestJS + Python ML) cheaply, ideally **free when idle**
   — your traffic is small and bursty (mornings and evenings, Philippine time).
2. A managed **PostgreSQL** database (your data is already Postgres).
3. **File storage** with private, expiring links (your app already works this way).
4. A **login system** that's free at your scale.
5. **Push notifications** to Android.
6. A smooth road to the **Play Store**.
7. A bill a student/small business can pay, with a generous free trial.
8. Low latency to the **Philippines**.

## The comparison

| Criterion | AWS | Azure | Google Cloud |
|---|---|---|---|
| Container hosting | App Runner is in **maintenance mode** (2026); the real option is ECS Fargate — powerful but more moving parts, and it **can't scale to zero** (you pay 24/7) | Container Apps — good, scales to zero, pricing close to Google's | **Cloud Run** — scales to zero, fastest cold starts of the three, dead-simple deploys |
| Free compute tier | Limited | Monthly grant | **2M requests + generous CPU/RAM free every month** — your early traffic likely fits inside it |
| Managed Postgres | RDS — solid, ~$15+/mo minimum | Flexible Server — B1ms ~$13+/mo | **Cloud SQL** — smallest instance ~$8–12/mo |
| Login system | Cognito (free tier, clunky developer experience) | Entra External ID | **Firebase Auth — free to 50,000 monthly users**, and your backend already ships the Firebase SDK |
| Push notifications | SNS → **wraps FCM anyway** for Android | Notification Hubs → **wraps FCM anyway** | **FCM natively — already integrated in your app today** |
| Play Store synergy | None | None | **Same Google account family**: Play Console, Firebase, and Cloud in one ecosystem |
| Free trial | $200–300 credits (varies by program) | $200 credits / 30 days | **$300 credits / 90 days** |
| Region for PH | Singapore (no PH region) | Singapore (no PH region) | Singapore (no PH region) — **tie** |
| Learning curve | Steepest | Middle | **Gentlest for this stack** |

Three things decide it:

1. **You're already half on Google.** Push notifications (FCM) run on Firebase
   today, in both the backend and the app. Choosing AWS or Azure means keeping
   a Google dependency *anyway* — every Android push service is FCM under the
   hood. Choosing Google means one vendor, not two.
2. **Scale-to-zero fits your traffic.** A community courier service does not
   get requests at 3 AM. On Cloud Run, idle time costs ₱0. On AWS Fargate,
   idle time costs money 24/7. AWS's scale-to-zero product (App Runner) is in
   maintenance mode — a bad sign to build a new product on in 2026.
3. **The Play Store is Google.** Your developer account, crash reporting,
   testing tracks, and cloud console live under one roof.

**Where the others would win instead** (so you know this was a real
comparison): AWS wins for large enterprises needing every service imaginable
and for steady 24/7 high traffic (Fargate's always-on pricing is the cheapest
of the three). Azure wins if you're a Microsoft shop (Office 365, Active
Directory, .NET). Neither applies to you.

---

## What you'll actually use on Google Cloud

| Google product | The job it does | What it costs you (realistically) |
|---|---|---|
| **Cloud Run** | Runs the backend container | ~₱0–300/mo (free tier covers most of it) |
| **Cloud SQL (PostgreSQL)** | The database | ~₱500–900/mo — your biggest line item |
| **Cloud Storage (GCS)** | POD photos, signatures, avatars | ~₱10–60/mo |
| **Firebase Authentication** | Accounts and passwords | ₱0 (free to 50k users/month) |
| **Firebase Cloud Messaging** | Push notifications | ₱0 (always free) |
| **Secret Manager** | Safely stores passwords/keys the backend needs | ~₱0–20/mo |
| **Artifact Registry** | Stores your container images | ~₱10–30/mo |
| **Cloud Logging/Monitoring** | Logs, alerts, uptime checks | ₱0 at your scale |

One honest caveat about Cloud Run: because it scales to zero, the very first
request after a quiet period takes ~1–3 seconds longer (a "cold start"). For
a delivery app this is fine. If it ever annoys you, ~₱600/mo keeps one
instance always warm — a decision for later, not now.

➡ Next: [03-accounts-and-costs.md](03-accounts-and-costs.md) — the exact
accounts to create and the full bill.

---

*Sources used for this comparison:*
[Cloud Run pricing](https://cloud.google.com/run/pricing) ·
[2026 price comparison: Fargate vs Container Apps vs Cloud Run](https://sliplane.io/blog/comparing-prices-aws-fargate-vs-azure-container-apps-vs-google-cloud-run) ·
[App Runner maintenance mode & alternatives](https://northflank.com/blog/aws-app-runner-alternatives) ·
[Cloud SQL pricing](https://cloud.google.com/sql/pricing) ·
[Firebase pricing](https://firebase.google.com/pricing) ·
[GCP locations](https://cloud.google.com/about/locations)
