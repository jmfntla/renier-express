# 03 — Accounts to Create and What Everything Costs

## Part 1: The accounts (do these in order)

### 1. A dedicated Google account for the business
Don't run a company on `jmfntla@gmail.com`. Create something like
`renierexpress.ops@gmail.com` and use it for everything below. Turn on
**2-Step Verification immediately** — this account will control your app, your
servers, and your data. Store the password + recovery codes in a password
manager (Bitwarden is free).

### 2. Google Cloud account — [console.cloud.google.com](https://console.cloud.google.com)
- Sign up with the business account. Requires a credit/debit card
  (a PH debit card with online-transactions enabled works).
- New accounts get **$300 (~₱17,000) of credits valid 90 days** — realistically
  this covers your entire staging period and first months of production.
- You will create **two "projects"** (Google's word for isolated environments):
  `renier-express-staging` and `renier-express-prod`. The agent doc set
  handles the details.
- **Set a budget alert on day one** (Billing → Budgets): alert at ₱500, ₱1,000,
  ₱2,000. This is your smoke alarm against surprise bills.

### 3. Firebase — [console.firebase.google.com](https://console.firebase.google.com)
Free. Firebase "projects" attach to the Google Cloud projects you just made —
same account, one click. This gives you Authentication and keeps your existing
push notifications.

### 4. Google Play Console — [play.google.com/console](https://play.google.com/console)
- **$25 (~₱1,450) one-time fee**, pay once, forever.
- Register as a **personal account** (an "organization" account requires
  registered-business paperwork — a D-U-N-S number; not worth it until Renier
  Express is a registered business).
- **Identity verification is required** (government ID) and can take a few
  days — start this early, it blocks everything else on the Play side.
- Because new personal accounts must run a **closed test (12 testers, 14
  days)** before going public, the account creation should happen in Phase 1,
  not the week you want to launch. Details in
  [05-play-store-guide.md](05-play-store-guide.md).

### 5. GitHub (you already have this)
The deploy robots (GitHub Actions) live in your existing repo. Free tier is
plenty. Just make sure the repo is **private**.

### Optional, can wait
- **A domain name** (e.g. `renierexpress.ph`, ~₱600–900/yr). Cloud Run gives
  you a free HTTPS web address out of the box (`something.run.app`) — ugly but
  perfectly functional. Buy the domain when you want to look professional; you
  will need *some* public web page anyway for the privacy policy (a free
  GitHub Pages page also works).

---

## Part 2: The bill

### One-time costs

| Item | Cost |
|---|---|
| Google Play developer registration | **$25 (~₱1,450)** |
| Everything else | ₱0 |

### Monthly costs — realistic estimate (production + staging)

| Item | Monthly (USD) | Monthly (₱ approx.) | Notes |
|---|---|---|---|
| Cloud SQL database (production) | $9–15 | ₱520–870 | The one thing that costs money while idle |
| Cloud SQL database (staging) | $0–3 | ₱0–170 | **Stopped when not testing** — you pay only pennies for storage |
| Cloud Run (backend compute) | $0–5 | ₱0–290 | Free tier covers ~2M requests/mo; you'll be far under |
| Cloud Storage (photos) | $0.5–1 | ₱30–60 | Grows slowly with POD photos |
| Firebase Auth + FCM | $0 | ₱0 | Free at your scale |
| Secret Manager, Artifact Registry, logging | $0.5–1 | ₱30–60 | Rounding-error costs |
| **Total steady state** | **~$10–25** | **~₱600–1,500** | |

And remember: the **first ~90 days are effectively free** ($300 credit).

### Costs that appear only if the app succeeds wildly
More than ~50,000 monthly users (auth fees kick in), heavy photo traffic
(bandwidth), or needing a bigger database (~$30–60/mo tiers). These are
good problems; nothing in this plan locks you out of scaling up.

### Where beginners get surprise bills (and how you're protected)
1. **Leaving big test resources running.** Mitigation: budget alerts + the
   agent docs stop staging when idle.
2. **Exposed secret keys** (someone mines crypto on your account). Mitigation:
   keys live in Secret Manager, never in the code; the repo stays private;
   2-Step Verification on the Google account.
3. **Infinite loops calling paid APIs.** Your only metered external API is
   Google Maps on the phones — set a quota cap in the console (the agent doc
   covers it).

---

## Part 3: Your pre-flight checklist

- [ ] Business Google account created, 2FA on, recovery codes saved
- [ ] Google Cloud signed up, $300 credit active, budget alerts set (₱500/1k/2k)
- [ ] Firebase console reachable with the same account
- [ ] Play Console paid ($25) and **identity verification submitted**
- [ ] GitHub repo private; you and the agent have access
- [ ] Decided: privacy policy hosted on GitHub Pages (free) or a real domain
- [ ] 12+ DCPH members recruited as testers (names + the Gmail addresses they
      use on their phones — you'll need the emails for the tester list)

➡ Next: [04-the-roadmap.md](04-the-roadmap.md) — the four phases, in order.
