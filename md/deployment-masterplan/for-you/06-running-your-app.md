# 06 — Running Your App After Launch

Deployment is a milestone; operations is a routine. Here's the non-engineer's
version of "keeping the lights on."

## Your three dashboards

| Dashboard | URL | What you look at |
|---|---|---|
| **Google Play Console** | play.google.com/console | Installs, crashes ("Android vitals"), reviews, update rollouts |
| **Google Cloud Console** | console.cloud.google.com | Is the backend healthy? What's the bill? |
| **Firebase Console** | console.firebase.google.com | User sign-ins, push notification delivery |

Bookmark all three, on the business account.

## The weekly 15-minute check

1. **Play Console → Android vitals**: crash-free rate should be >99%. A sudden
   drop = tell the agent, with the crash name from the list.
2. **Cloud Console → Billing**: is the month-to-date number what you expect
   (~₱600–1,500)? Anything weird = investigate the same day.
3. **Cloud Console → Cloud Run → renier-api**: the request graph should look
   like your business (busy days busy, quiet nights quiet). Error percentage
   (4xx/5xx) should be a thin sliver.
4. **Play reviews**: reply to anything under 4 stars politely and honestly.
5. Ask the admin (Mr. Alvarez): anything feel slow or broken this week?

## The monthly 30-minute check

- Verify a **database backup restore drill** happened (the agent automates
  backups; once a quarter, actually test restoring one — a backup you've never
  restored is a rumor, not a backup).
- Review Google Cloud's email about upcoming changes/deprecations (rarely
  urgent, never skip reading the subject lines).
- Check remaining free-trial credit (first 3 months) so the transition to
  real billing isn't a surprise.

## When something breaks — the triage script

**"The app won't load / everyone's stuck"**
1. Cloud Console → Cloud Run → is the error rate spiking red?
2. Cloud Console → Cloud SQL → is the database instance green?
3. Screenshot what you see, tell the agent: *"Production down since [time],
   Cloud Run errors say [message]"*. A precise report cuts fix time in half.
4. The rollback plan (agent doc 07) means the previous working version can be
   restored in minutes — you never have to fix forward under pressure.

**"One user has a weird problem"**
Get: their role (member/rider), their phone model, what they tapped, what they
expected, a screenshot. File it; batch these for the agent weekly unless it
blocks deliveries today.

**"Google emailed me something scary about the app"**
Usually: a policy change (deadline months away), the annual target-API bump,
or a Data Safety mismatch. Forward to the agent; almost nothing from Google
requires same-day action, but never ignore it.

## Costs as you grow

| Situation | What changes | Rough new bill |
|---|---|---|
| Now (≤ few hundred users) | Nothing | ~₱600–1,500/mo |
| Cold starts start to annoy | Keep 1 backend instance warm | +~₱600/mo |
| Thousands of users | Bigger database tier | ~₱2,000–4,000/mo total |
| ML retraining weekly at scale | Slightly more Cloud Run time | Pennies |

## The disciplines that prevent 90% of disasters

1. **Never share the business Google account password.** Add people with
   limited roles instead (both consoles support this).
2. **Never change production settings by hand** "just this once" — everything
   goes through the agent and the repo, so there's always a record and a
   rollback.
3. **Keep the ₱ budget alerts on** forever.
4. **Keep staging alive** (stopped when unused — it's nearly free). Every
   change proves itself on staging first. The day you skip this is the day
   you break Saturday deliveries.
5. **The annual Android update is not optional** (every August). Put it in the
   calendar now.

## Your support channels (decide these before launch)

- A **support email** on the store listing (checked at least every 2 days).
- The existing **DCPH group chat** as the de-facto fast lane — fine, but copy
  real bugs into the tracker so they don't evaporate.
- In-app Help/Support screens already exist — keep their content current.
