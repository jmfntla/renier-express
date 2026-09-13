# Objective 2 — Booking, order management, and role-based access

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-02.csv`](data/objective-02.csv)

> *To design and develop a centralized booking and order management module with
> role-based access control for administrators, members, and riders.*

**Result: 309 of 309 (100.00%) — Met.** Pass mark 100%.

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O2-TC-04](#rx-o2-tc-04) | 126 | 126 | 0 | 100.00% | Pass |
| [RX-O2-TC-04b](#rx-o2-tc-04b) | 81 | 81 | 0 | 100.00% | Pass |
| [RX-O2-TC-10](#rx-o2-tc-10) | 91 | 91 | 0 | 100.00% | Pass |
| [RX-O2-TC-11](#rx-o2-tc-11) | 5 | 5 | 0 | 100.00% | Pass |
| [RX-O2-TC-05](#rx-o2-tc-05) | 2 | 2 | 0 | 100.00% | Pass |
| [RX-O2-TC-06](#rx-o2-tc-06) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O2-TC-12](#rx-o2-tc-12) | 1 | 1 | 0 | 100.00% | Pass |
| **Total** | **309** | **309** | **0** | **100.00%** | **Pass** |

## Why the pass mark is 100%

Every test here is about access control. A 95% pass mark would mean accepting
that one call in twenty reaches data it should not. "99.2% secure" describes a
system with a hole in it, so a single failure fails the objective regardless of
how many results passed.

Every check is made against the API directly rather than through the app. A
button the interface does not draw is not access control — the page is still
there for anyone who knows the address.

---

## RX-O2-TC-04

**Negative authorization matrix: every role is denied every other role's routes**

| | |
|---|---|
| Layer | API |
| Results | 126 |
| Writes data | No |
| Source | [`qa/src/cases/o2-access.ts:73`](../../../qa/src/cases/o2-access.ts) |

**What it proves.** That each of the three roles cannot reach any page
belonging to the other two. This is the half of the objective a demonstration
always skips: showing that an admin can manage orders proves nothing about
whether a rider can too.

**How it works.** It reads the reviewed access record
(`qa/src/data/access-matrix.ts`), takes every page carrying a role restriction,
and calls it once as each role *not* permitted on it. 63 restricted pages × the
roles excluded from each = 126 calls.

Each result names the role, the page, and which roles are actually allowed, so
a failure identifies itself without further digging.

**Pass criteria.** Every call returns `403 Forbidden`. Not 401, not 404 — 403,
meaning the caller was identified and refused.

**Why this runs safely against live data.** NestJS runs guards before the
request reaches the handler, so a refused role is turned away before any
database query. Every page is called with a placeholder record ID that does not
exist, and the request never gets far enough for that to matter. The whole
matrix therefore runs against staging without creating or reading a single row.

**Notes.** Pages present in the source but not yet deployed answer 404 to
everyone, including the role that owns them. Those are detected by probing with
a permitted role first, skipped, and counted separately — a deployment lag must
not read as a security failure.

**Result.** 126 of 126. Every role refused on every page belonging to another.

---

## RX-O2-TC-04b

**Permitted roles pass the guard on their own routes**

| | |
|---|---|
| Layer | API |
| Results | 81 |
| Writes data | No |
| Source | [`qa/src/cases/o2-access.ts:129`](../../../qa/src/cases/o2-access.ts) |

**What it proves.** That access control has not been tightened into
uselessness. TC-04 alone would pass on a system that refused everyone.

**How it works.** The mirror of TC-04: every restricted page is called as each
role that *is* permitted on it.

**Pass criteria.** The call is answered anything other than 401 or 403. A 404
or a 400 is a pass here — the placeholder record ID does not exist, so reaching
the handler and being told so is proof the guard let the caller through.

**Result.** 81 of 81. No permitted role was wrongly blocked.

---

## RX-O2-TC-10

**Every guarded route rejects an anonymous caller**

| | |
|---|---|
| Layer | API |
| Results | 91 |
| Writes data | No |
| Source | [`qa/src/cases/o2-access.ts:180`](../../../qa/src/cases/o2-access.ts) |

**What it proves.** That every page requiring a login actually requires one.
Roles are the second gate; this is the first.

**How it works.** Calls all 91 protected pages with no credentials at all.

**Pass criteria.** Every call returns `401 Unauthorized`.

**Notes.** The pages deliberately reachable without logging in — the download
page, the login and registration endpoints, and the DCPH ID upload an applicant
needs before they have an account — are excluded by the reviewed record, not by
this test guessing. That list is reviewed by a human, which is what TC-12
enforces.

**Result.** 91 of 91.

---

## RX-O2-TC-11

**Tampered, malformed and foreign tokens are rejected**

| | |
|---|---|
| Layer | API |
| Results | 5 |
| Writes data | No |
| Source | [`qa/src/cases/o2-access.ts:208`](../../../qa/src/cases/o2-access.ts) |

**What it proves.** That a login token cannot be forged or altered. TC-10
proves a caller needs *a* token; this proves they need a *genuine* one.

**How it works.** Five forgeries are presented to an admin-only page:

| Attempt | What it is |
|---|---|
| Empty string | No token where one is expected |
| Random text | A token that is not a token |
| Tampered signature | A real token with its last signature character changed |
| `alg:none` downgrade | A forged token claiming to need no signature at all, with an admin role inside |
| Payload only | A real token with its signature stripped off |

**Pass criteria.** All five return 401.

**Notes.** The `alg:none` attempt is the one that matters. It is the classic
JWT forgery: a token that declares it requires no signature, so a naive library
accepts whatever role it claims. It is refused.

**Result.** 5 of 5.

---

## RX-O2-TC-05

**A member cannot read another member's booking by id**

| | |
|---|---|
| Layer | API |
| Results | 2 |
| Writes data | No |
| Source | [`qa/src/cases/o2-access.ts:259`](../../../qa/src/cases/o2-access.ts) |

**What it proves.** That bookings are private between members, not merely
filtered out of each member's list. Hiding a record from a list is not the same
as refusing it when asked for by name.

**How it works.** Finds a booking belonging to a different member (the seeding
script creates a second member for exactly this), then requests it — and its
tracking view — as the test member.

**Pass criteria.** Both requests are refused with 403 or 404.

**Preconditions.** A booking owned by a different member must exist. If none
does, the test reports **not run** with that reason rather than passing on an
empty check. Run `cd qa && npm run seed` to create one.

**Result.** 2 of 2.

---

## RX-O2-TC-06

**Logout-everywhere immediately revokes an already-issued token**

| | |
|---|---|
| Layer | API |
| Results | 3 |
| Writes data | **Yes** — needs `--allow-mutations` |
| Source | [`qa/src/cases/o2-access.ts:316`](../../../qa/src/cases/o2-access.ts) |

**What it proves.** That signing out everywhere takes effect at once rather
than when the token would have expired on its own. Tokens here last 30 days, so
"it expires eventually" is not a security property.

**How it works.** Confirms a token works, calls `POST /auth/logout-all` with
it, then presents the same token again.

**Pass criteria.** The token works before, the logout is accepted, and the
same token is answered 401 afterwards.

**Notes.** This test disables the suite's own automatic retry. The client
normally re-authenticates once when a cached token is refused — which is right
when a deploy or a password rotation invalidates a session mid-run, and exactly
wrong here, where the 401 *is* the result being measured.

**Result.** 3 of 3.

---

## RX-O2-TC-12

**The reviewed access matrix still matches the decorators in source**

| | |
|---|---|
| Layer | API (source analysis) |
| Results | 1 |
| Writes data | No |
| Source | [`qa/src/cases/o2-access.ts:362`](../../../qa/src/cases/o2-access.ts) |

**What it proves.** That nobody has changed who can reach what without a human
noticing.

**How it works.** Reads all 120 routes out of the controllers, extracts each
one's role rules, and compares them against
[`qa/src/data/access-matrix.ts`](../../../qa/src/data/access-matrix.ts) — a
record of what access *should* be, generated once and then reviewed by hand.

The two-step matters. Extracting the rules from source tells you what access
control *says*, not what it *should* say. When the two disagree, one of them is
a defect, and a person decides which.

**Pass criteria.** Every reviewed rule matches source, no reviewed route has
disappeared, and no route exists that nobody has reviewed.

**Notes.** This is the only test here that reads code rather than calling the
running system, so it needs no server, no database and no credentials. It runs
as its own job on every pull request (`QA (access-control drift)`), where it
takes seconds.

It has already earned its place: it flagged a newly added admin endpoint within
minutes of that endpoint being written, before anyone had decided who should be
able to reach it.

**A failure here is not a bug to work around.** The fix is to review the change
and update the record.

**Result.** 1 of 1 — 120 reviewed rules, 120 matching.

---

## Conclusion

Objective 2 is met.

The booking and order management module confines each role to its own surface,
proven by 309 checks made at the API rather than through the interface, with no
exceptions. Token forgery, including the `alg:none` downgrade, is refused.
Sessions can be revoked immediately. Bookings are private between members when
requested by name, not merely hidden from a list.

The access rules themselves are recorded, reviewed, and checked against the
source on every pull request, so this result does not silently decay.
