# Push Notifications (FCM)

How to turn push delivery on, and how to tell — without reading server logs —
whether it is on right now.

## Current state

Push has never been delivered. Verified on 2026-09-11 against staging
(`https://renier-api-staging.up.railway.app`) with a real handset (Samsung
SM-A515F, Android 13, app v1.0.6, `POST_NOTIFICATIONS` granted):

- the app registers a device token correctly on login (a row in `device_tokens`
  appears at the moment of login; 37 tokens on file at the time of the check)
- a status change to `out_for_delivery` fires and creates the in-app
  notification ("Order RE-20260911-0055 is out for delivery")
- `delivery.push` is `true` in the member's notification preferences
- zero notifications reach the device shade

Re-checked on 2026-09-13 against the same staging deployment: still
`configured: false`, now `missing_credentials` (the `FIREBASE_*` variables are
not set on Railway at all), with 38 device tokens on file and `attempted: 0`.
No push has ever been attempted from that process.

The cause is environment, not code. `FIREBASE_PRIVATE_KEY` on Railway is the
literal placeholder from `backend/.env.example` — 61 characters, where a real
service-account key is around 1700. Everything downstream behaves exactly as
designed for that input: the client is never built, each send is logged and
skipped, and the request that triggered it still answers 2xx.

What made this expensive to find is that a dead push channel used to be
indistinguishable from a working one on every surface a person can see. The
changes below fix the visibility. **They do not turn push on** — that needs a
real key, and generating one is a human step in the Firebase console.

## Turning push on

### 1. Generate a service-account key

In the [Firebase console](https://console.firebase.google.com/) for project
`renier-express-17c7d`:

**Project settings → Service accounts → Generate new private key**

That downloads a JSON file. It is a credential: it is not committed, not pasted
into a chat, and not stored in the repo. Delete the download once the three
values below are in Railway.

### 2. Set three variables on Railway

From the downloaded JSON, on the backend service (**Variables**):

| Variable | JSON field | Example |
| --- | --- | --- |
| `FIREBASE_PROJECT_ID` | `project_id` | `renier-express-17c7d` |
| `FIREBASE_CLIENT_EMAIL` | `client_email` | `firebase-adminsdk-xxxxx@renier-express-17c7d.iam.gserviceaccount.com` |
| `FIREBASE_PRIVATE_KEY` | `private_key` | `-----BEGIN PRIVATE KEY-----\nMIIEv...\n-----END PRIVATE KEY-----\n` |

**The `\n` escaping matters.** The JSON field contains real newlines; a Railway
variable is a single line. Paste the value with its newlines written as the two
characters `\` and `n`, exactly as they appear inside the JSON file, and wrap
it in double quotes. `FcmPushTransport.createMessagingClient()` restores them:

```ts
.replace(/\\n/g, '\n')   // \n escapes back to real newlines
.replace(/^"|"$/g, '')   // strip the surrounding quotes
```

A key pasted with real newlines intact also works if Railway preserves them;
the escaped single-line form is what to use when it does not.

### 3. Leave `backend/.env.example` alone

It must keep its placeholder:

```
FIREBASE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"
```

That placeholder is load-bearing. `FcmPushTransport` rejects any key
containing `...`:

```ts
if (!projectId || !clientEmail || !privateKey || privateKey.includes('...')) {
```

Without that check, a developer who copies `.env.example` to `.env` hands
firebase-admin a key it can only reject later, at send time, once per token.
(A copy of `.env.example` now also sets `PUSH_TRANSPORT=log`, below, so the
question does not arise locally — but the guard has to keep working for anyone
whose `.env` predates that line.)
The `...` elision is the signal that the file is a template — so if the
placeholder is ever rewritten without it, this guard stops working and the
`placeholder_private_key` reason below becomes unreachable.

## Checking whether push is on

### The admin endpoint

`GET /admin/notifications/status` (admin role) reports the messaging client's
state, how many device tokens could be delivered to, and what has happened on
this instance:

```json
{
  "transport": "fcm",
  "configured": false,
  "disabledReason": "placeholder_private_key",
  "activeDeviceTokens": 37,
  "attempted": 12,
  "succeeded": 0,
  "failed": 0,
  "retired": 0,
  "skippedDisabled": 12,
  "lastAttemptAt": "2026-09-11T12:03:41.220Z",
  "lastSuccessAt": null,
  "lastError": "FCM disabled (placeholder_private_key)"
}
```

`attempted` always equals `succeeded + failed + retired + skippedDisabled`.

`transport: "fcm"` and `configured: true` with a non-null `lastSuccessAt` is the
only combination that means push is actually being delivered to real phones —
`transport: "log"` is configured and succeeding too, and sends nothing.
`disabledReason` is one of:

| Reason | Fix |
| --- | --- |
| `placeholder_private_key` | `FIREBASE_PRIVATE_KEY` is still the `.env.example` value. Step 1. |
| `missing_credentials` | One or more of the three variables is unset. Step 2. |
| `initialization_failed` | firebase-admin rejected the credentials — usually mangled `\n` escaping. See `lastError`. |

The counters are in memory and reset on restart. That is deliberate: the
question they answer is "has a push left *this* process", and a figure that
survived a redeploy would answer a different, less useful one.

### Dead tokens, and what the first real send does

`device_tokens` has been accumulating for months against a channel that has
never sent anything, so a meaningful share of the rows are uninstalled apps and
rotated registrations. FCM only tells you which ones by refusing them, so the
first real send is also the first time that cleanup runs.

`FcmService.isDeadTokenError` decides. It retires a token on:

| Code | Means |
| --- | --- |
| `messaging/registration-token-not-registered` | app uninstalled, or the token was revoked (`UNREGISTERED` / `NOT_FOUND` from the v1 API) |
| `messaging/invalid-registration-token` | the legacy code for a malformed token |
| `messaging/invalid-argument` **whose message names the registration token** | what the HTTP v1 API — the one firebase-admin v13 speaks — actually returns for a malformed token |

The qualifier on the last row is the point of it: `INVALID_ARGUMENT` is also
what an unusable message payload returns, so retiring on the bare code would
empty the whole table the first time a caller sent a bad `data` key. Only the
server's own message separates the two.

`messaging/mismatched-credential` is deliberately **not** retired. It means the
server is holding the wrong project's credentials — one mistyped Railway
variable — and every token would fail it. Retiring on that would cost all 38
rows over a misconfiguration, and each of those users would have to reopen the
app to register again.

Retirement is counted as `retired`, not `failed`, and does not touch
`lastError`. So a healthy first send against a stale table reads:

```json
{ "attempted": 38, "succeeded": 21, "retired": 17, "failed": 0, "lastError": null }
```

That is cleanup, not breakage. `failed` and `lastError` are reserved for
something an admin needs to act on.

## Local development: `PUSH_TRANSPORT`

Push has no local equivalent of a Firebase project, so a developer running the
backend with no credentials used to get silent no-ops — the same invisibility
this document exists to fix, just on a smaller stage. `PUSH_TRANSPORT` is the
same lever as `MAIL_TRANSPORT`:

| Value | Behaviour |
| --- | --- |
| `fcm` | Firebase Cloud Messaging, using the three `FIREBASE_*` variables. **The default when unset**, so Railway keeps really sending. |
| `log` | Writes the push to the Nest logger and keeps it in an in-memory outbox. Sends nothing, needs nothing. |

Mail defaults to `log` and push defaults to `fcm`, which is the one difference
worth knowing. Mail defaults that way so an unconfigured deployment fails
visibly; push already has `GET /admin/notifications/status` reporting exactly
that, and if `log` were the default then the day a real service-account key
reached Railway, an environment variable nobody set would still be swallowing
every send. `backend/.env.example` carries `PUSH_TRANSPORT=log`, so a fresh
local checkout gets the offline transport without anyone choosing it. A `.env`
that predates that line keeps the `fcm` default and, with the placeholder key,
keeps no-opping — add the line to pick up the outbox.

An unknown value is a boot failure rather than a silent fallback, the same as
`MAIL_TRANSPORT`.

The outbox is what lets a suite assert on a push without a handset —
`test/app.e2e-spec.ts` registers a device token, books an order, and checks
that a push was addressed to that token carrying the new order's `orderId`:

```ts
push = moduleFixture.get(FcmService).transport as LogPushTransport;
```

What it cannot tell you is whether a phone would have shown it. Only
`qa/device/push-check.mjs` answers that, and it refuses to run against a server
on the `log` transport.

## The three app states

Android treats them as three different code paths, and only one of them works
without the app doing something:

| State | What handles it |
| --- | --- |
| background | The FCM SDK posts the `notification` payload to the tray itself. |
| killed | Same — the system posts it and launches the app on tap, which reads it back through `FirebaseMessaging.instance.getInitialMessage()`. |
| foreground | **Nothing, by default.** Android suppresses the tray entry and the message arrives on `FirebaseMessaging.onMessage` instead. |

The foreground case is handled in `mobile/lib/services/push_notifications.dart`
(`PushNotifications.showForeground`), which mirrors the message into the shade
as a local notification on the `renier_express_alerts` channel, and shows a
snackbar with an **Open** action. It matters more here than it sounds: an admin
watching the app is exactly the person who would otherwise conclude that
nothing arrived.

Tapping any of the three resolves through one function,
`resolveNotificationRoute` in `mobile/lib/services/notification_routes.dart`,
which reads `orderId` / `batchId` / `profileId` out of the FCM `data` map and
returns a per-role route. `mobile/test/notification_routing_test.dart` covers
what it returns; a handset is what confirms the tap gets there at all.

### The startup log

A disabled client logs at `warn`, or `error` when `NODE_ENV=production`:

```
FCM disabled: push notifications will not be delivered. FIREBASE_PRIVATE_KEY is
still the .env.example placeholder. See docs/workflow/PUSH-NOTIFICATIONS.md.
```

### On a real handset

Once a key is set, verify end to end from a connected Android device:

```bash
cd qa && npm run push:check
```

`qa/device/push-check.mjs` backgrounds the app, fires a status change, and polls
the notification shade, using the in-app notification as a control — so a FAIL
distinguishes "the event never fired" from "the event fired and no push
arrived". `--state killed` and `--state fore` cover the other app states.

## Scope

Research objective 5 claims three notification channels: in-app, push and SMS.
As of 2026-09-14 in-app works and SMS is in the app. Push is implemented but has
never been delivered (this document).

**SMS is a deep link, not a server-side send.** The rider taps Message on a stop
and the handset's own messaging app opens on a prefilled body addressed to the
contact; a person presses send. There is no provider, no gateway and no
server-side send path, and none is claimed — so SMS is a channel the product
offers rather than one the system dispatches. It is covered by
`mobile/test/sms_deep_link_test.dart` and `RX-O5-TC-09`; see
[objective-05-notifications.md](../../qa/objectives/objective-05-notifications.md).
Push is the one channel of the three that is meant to be dispatched by the
system and does not yet arrive.
