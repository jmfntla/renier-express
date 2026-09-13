# Objective 7 — DCPH membership verification

[← Objective Test Map](../OBJECTIVE-TEST-MAP.md) · Evidence: [`data/objective-07.csv`](data/objective-07.csv)

> *To restrict platform access to verified DCPH members through a dual-pathway
> membership verification mechanism that supports DCPH collector ID upload with
> admin review as the primary method and admin-generated expiring codes as a
> secondary method.*

**Result: 24 of 24 (100.00%) — Met.** Pass mark 100%.

| Test | Results | Passed | Failed | Rate | Verdict |
|---|---:|---:|---:|---:|---|
| [RX-O7-TC-03](#rx-o7-tc-03) | 4 | 4 | 0 | 100.00% | Pass |
| [RX-O7-TC-04](#rx-o7-tc-04) | 2 | 2 | 0 | 100.00% | Pass |
| [RX-O7-TC-06](#rx-o7-tc-06) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O7-TC-06b](#rx-o7-tc-06b) | 8 | 8 | 0 | 100.00% | Pass |
| [RX-O7-TC-07](#rx-o7-tc-07) | 3 | 3 | 0 | 100.00% | Pass |
| [RX-O7-TC-08](#rx-o7-tc-08) | 4 | 4 | 0 | 100.00% | Pass |
| **Total** | **24** | **24** | **0** | **100.00%** | **Pass** |

## Why the pass mark is 100%

This objective is a gate. A gate that holds 95% of the time is not a gate —
it is a queue with a gap in it. One bypass fails the objective regardless of
how many refusals worked.

## Why the primary pathway is tested differently

The objective names two pathways. They are not equally testable from an API
suite:

| Pathway | Testable here? |
|---|---|
| Admin-generated expiring code | **Fully** — mint, use, expire, reuse, guess |
| DCPH collector ID upload with admin review | **Partly** — the upload surface and the gate, not the human review |

The ID-upload pathway ends in a person looking at a photograph and deciding.
What is tested here is the part that can be: that the upload endpoint validates
what it accepts, and that an unverified applicant is refused member features
regardless of pathway. The approval itself belongs to a manual or app-layer
test.

---

## RX-O7-TC-03

**An invite code admits exactly one member, then is spent**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | **Yes** — creates an account |
| Source | [`qa/src/cases/o7-verification.ts:123`](../../../qa/src/cases/o7-verification.ts) |

**What it proves.** The secondary pathway works, and works **once**. A code
that admitted two people would be a shared password, not an invitation.

**How it works.** Mints a fresh code as admin, registers one applicant with it,
then attempts a second registration with the same code.

**Pass criteria.** Four assertions — the first registration succeeds, the
second is refused, the new member exists, and **the new member is approved
rather than left pending**.

**Why the fourth matters.** The whole point of the code pathway is immediate
admission without manual review. A member left sitting in a pending queue has
been admitted by a pathway that did not actually admit them, which would be a
silent failure of the feature while every other assertion passed.

**Notes.** Each run creates a real account. They are suspended afterwards
rather than deleted — the API has no member delete — so the test environment
accumulates suspended `qa.o7.*` accounts over time. That is expected.

**Result.** 4 of 4.

---

## RX-O7-TC-04

**Expired invite codes are rejected**

| | |
|---|---|
| Layer | API |
| Results | 2 |
| Writes data | No |
| Source | [`qa/src/cases/o7-verification.ts:195`](../../../qa/src/cases/o7-verification.ts) |

**What it proves.** That "expiring" in the objective is real. A code that never
stops working is a permanent back door left in whatever chat it was pasted into.

**How it works.** Two parts. First, mints a code and confirms it carries an
expiry at all — codes live 20 minutes. Second, finds a code the admin list
already reports as expired and attempts to register with it.

**Why it does not wait.** Waiting 20 minutes inside a test suite is not
practical, so it uses a code that has already lapsed. If none has yet, the test
reports **not run** with that reason rather than passing on nothing.

**Pass criteria.** A minted code has a positive expiry, and an expired code
registers nobody.

**Result.** 2 of 2.

---

## RX-O7-TC-06

**Registration with neither a DCPH ID nor an invite code is refused**

| | |
|---|---|
| Layer | API |
| Results | 3 |
| Writes data | No |
| Source | [`qa/src/cases/o7-verification.ts:48`](../../../qa/src/cases/o7-verification.ts) |

**What it proves.** The gate the whole objective rests on: that there is no
third way in. Both pathways working means nothing if a plain sign-up also works.

**How it works.** Submits a complete, valid registration carrying no
verification evidence of any kind.

**Pass criteria.** Refused with 400, and the message names **both** pathways so
an applicant knows what to do next.

**Notes.** The message check is not decoration. A refusal that does not explain
what is missing sends the applicant to support instead of to a solution.

**Result.** 3 of 3.

---

## RX-O7-TC-06b

**Random, malformed and empty invite codes are rejected**

| | |
|---|---|
| Layer | API |
| Results | 8 |
| Writes data | No |
| Source | [`qa/src/cases/o7-verification.ts:80`](../../../qa/src/cases/o7-verification.ts) |

**What it proves.** That codes cannot be guessed.

**How it works.** Four candidates — `ZZZZZZZZZZ`, `not-a-code`, `0000000000`,
`aaaaaaaaaa` — each tried two ways: validated through the code-check endpoint,
and used in an actual registration. Eight results.

**Pass criteria.** No candidate is reported usable, and none registers anybody.

**Notes on enumeration.** The test also watches for the validation endpoint
behaving *differently* for a well-formed but non-existent code than for a
malformed one. A difference there is a small oracle: it tells an attacker which
guesses have the right shape, narrowing a search. Codes are 10 characters, so
that matters.

**Result.** 8 of 8.

---

## RX-O7-TC-07

**A suspended member cannot use member-only features**

| | |
|---|---|
| Layer | API |
| Results | 3 |
| Writes data | **Yes** — creates then suspends an account |
| Source | [`qa/src/cases/o7-verification.ts:302`](../../../qa/src/cases/o7-verification.ts) |

**What it proves.** That revoking someone's standing takes effect on the API,
not only on the screen — and takes effect **immediately**, not when their login
would have expired on its own.

**How it works.** Creates a throwaway member via invite code, confirms they can
reach member features, suspends them as admin, then retries with the same
session.

**Pass criteria.** Worked before, suspension accepted, refused after with 401
or 403.

**Notes.** Suspension sets an `isActive` flag and bumps the account's token
version, which invalidates every session immediately. `registrationStatus` stays
`approved` — they *were* approved, they are now inactive. Two separate facts,
and reading the wrong field gives the wrong answer about whether a suspension
worked.

**Result.** 3 of 3.

---

## RX-O7-TC-08

**The DCPH ID upload endpoint validates what it accepts**

| | |
|---|---|
| Layer | API |
| Results | 4 |
| Writes data | No |
| Source | [`qa/src/cases/o7-verification.ts:252`](../../../qa/src/cases/o7-verification.ts) |

**What it proves.** That the one page a stranger can post to does not accept
anything at all.

**Why it is reachable without logging in.** By design, and correctly: an
applicant uploading their collector ID has no account yet, so the endpoint
cannot require one. That makes it the most exposed surface in the product — the
only place an unauthenticated caller can send a payload.

**How it works.** Two malformed submissions — a JSON body with no file, and a
completely empty body — each checked twice.

**Pass criteria.** Both are refused with a 4xx. And, separately, **neither
produces a 500**. A server error here means a stack trace reachable by anyone
on the internet, and it is a different failure from a rejection.

**Result.** 4 of 4.

---

## Conclusion

Objective 7 is met.

Both pathways admit correctly, and every refusal case refuses: codes are spent
after one use, expire, cannot be guessed, and registration without evidence of
either kind is refused with a message naming both routes. Suspension takes
effect immediately at the API rather than only in the interface.

**One limitation to state.** The human half of the primary pathway — an admin
looking at an uploaded collector ID and approving or rejecting it — is not
covered by these tests. What is covered is that the upload surface validates
its input and that an unverified applicant is refused member features. The
review decision itself belongs to a manual or app-layer test.
