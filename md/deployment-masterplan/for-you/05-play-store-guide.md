# 05 — Publishing on the Google Play Store, Step by Step

This is the bureaucratic half of the launch. None of it is hard; all of it is
picky. Work top to bottom.

## The rules that shape everything (2026)

1. **$25 one-time** developer registration + **identity verification**
   (government ID, sometimes address proof). Days of waiting — do it first.
2. **New personal accounts** (created after Nov 13, 2023 — yours will be) must
   run a **closed test with at least 12 testers opted in for 14 consecutive
   days** before they can apply for production access. Google reduced this
   from 20 to 12 in Dec 2024; in 2026 it's still 12/14.
3. **Target API level:** new apps/updates must currently target **Android 15
   (API 35)**; from **Aug 31, 2026** that becomes **Android 16 (API 36)**.
   Since your launch window straddles that date, the agent builds against 36
   from the start — one less future migration.
4. Uploads are **AAB files** (not APKs), and the app is enrolled in **Play App
   Signing** (Google holds the final signing key — this is standard and good:
   you can't lose the key).

## Step 1 — Account (Phase 0)

- Register at [play.google.com/console](https://play.google.com/console) with
  the business Google account → **Personal** account type → pay $25 → submit
  ID verification. Wait for the green check before proceeding.

## Step 2 — Create the app entry (Phase 2 start)

Console → *Create app*: name **Renier Express**, default language English
(you may add Filipino later), type **App**, **Free**. Free is the right and
safe choice — a free app can never be made paid later, but you don't sell the
app, you sell deliveries.

## Step 3 — The store listing (can be drafted early)

| Asset | Requirement | Suggestion |
|---|---|---|
| App name | ≤ 30 chars | `Renier Express` |
| Short description | ≤ 80 chars | e.g. "Scheduled & batch deliveries for the DCPH collector community." |
| Full description | ≤ 4,000 chars | Explain member-only registration clearly so random users aren't surprised by the approval gate |
| App icon | 512×512 PNG | From your design system |
| Feature graphic | 1024×500 | Required banner |
| Screenshots | ≥ 2, ideally 6–8 phone screenshots | Booking, tracking map, rider route, POD — your best screens |
| App category | — | Business (or Maps & Navigation) |
| Contact email | Public! | A support address, not your personal one |

## Step 4 — The compliance forms (where rejections happen)

- **Privacy policy (required — you use location and camera).** A page
  describing what you collect (name, contact, addresses, GPS while delivering,
  photos for proof of delivery), why, and how to request deletion. Hosted at a
  public URL — free GitHub Pages is fine. The agent set includes a template.
- **Data Safety form.** A questionnaire that must **match reality**. Yours
  declares: location (riders, while in use), photos (POD), personal info
  (name, contact, addresses) — all encrypted in transit, none sold. The agent
  doc has the exact mapping. Mismatches here are the #1 rejection reason.
- **Content rating questionnaire.** Honest answers → "Everyone."
- **App access.** Your app requires login and admin approval — you **must**
  give Google working reviewer credentials (a pre-approved member account and a
  rider account on production) or the reviewer bounces the app.
- **Permissions declarations.** Fine location is used *while the app is open*
  during deliveries (no background location — good, because background
  location triggers a much stricter review with a mandatory permissions video).

## Step 5 — Closed testing (the 14 days)

1. Agent uploads the signed AAB to the **Closed testing** track.
2. You add tester emails (the Gmail each tester's phone uses!) to the list.
3. Share the opt-in link in your DCPH group chat; each tester taps it, then
   installs from the Play Store like a normal app.
4. **Keep 12+ opted in for 14 consecutive days.** Dropping out and rejoining
   resets that person's clock. Recruit 15–18. App *updates* during the window
   are fine and encouraged.
5. Use the window honestly: real bookings, real rider runs. Google later asks
   you to describe your testing — genuine answers pass.

## Step 6 — Apply for production

Play Console prompts you when eligible. You answer a short questionnaire about
your test and who your users are. Review takes days (allow up to two weeks).

## Step 7 — Launch

- Choose **staged rollout**: 20% first. If crash metrics stay clean for a few
  days, roll to 100%. If something's wrong, halt the rollout with one click.
- First-ever review of a new app can take 1–7 days. Subsequent updates are
  usually faster.

## After launch — Play hygiene (recurring)

- Reply to reviews (visibly good for ranking and trust).
- **Every August**: Google raises the minimum target Android version. Budget
  one small update per year for this — non-negotiable, apps get delisted.
- Keep the Data Safety form in sync when features change (e.g. if SMS or
  payments ever get added).

---
*Sources:*
[Play Console testing requirements for new personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465) ·
[12-tester policy change](https://primetestlab.com/blog/google-play-changed-20-to-12-testers) ·
[Target API level requirements](https://support.google.com/googleplay/android-developer/answer/11926878) ·
[Android publishing guide 2026](https://foresightmobile.com/blog/complete-guide-to-android-app-publishing-in-2026)
