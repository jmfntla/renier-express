# Objective verification suite

Automated tests mapped one-to-one to the research objectives. Every test case
carries the ID from the objective verification plan (`RX-O<objective>-TC-<nn>`),
so a run's output can go into the paper's appendix without re-keying anything.

This is the **API layer** — the part that needs no phone and no emulator. It is
one of four layers:

| Layer | Runs | Covers |
|---|---|---|
| Backend unit specs | `cd backend && npm test` | booking validation, status rules, service logic |
| **API scenario suite** | **`cd qa && npm run qa`** | **access control, notification routing, GPS gates, verification, dashboard accuracy** |
| App flows (Maestro, real device) | `flows/` | the UI half of every objective |
| Python | `backend/python/benchmark/` | clustering quality, route optimality, forecast and ETA accuracy |

## Running it

```bash
cd qa
npm install
cp .env.example .env   # fill in the target and the three role accounts
npm run qa
```

Useful flags:

```bash
npm run qa -- --objective 2            # one objective
npm run qa -- --only RX-O2-TC-04       # one case
npm run qa -- --allow-mutations        # include cases that write data
npm run qa -- --run-id defense-run-1   # name the run; reports use this
```

Every run writes `results/<run-id>-api.json` (for the aggregator) and
`results/<run-id>-api.md` (for the appendix). Exit code is 1 if any case failed,
2 if the suite could not run at all.

**Read-only by default.** Cases that write data are marked `mutates` and skip
unless you pass `--allow-mutations`. This is so the suite can be pointed at a
shared environment without anyone having to think about it first.

## What the verdicts mean

| Verdict | Meaning |
|---|---|
| `PASS` | Every assertion in the case held. |
| `FAIL` | The system behaved wrongly. This is a defect. |
| `SKIP` | The case could not run — a missing precondition, or a mutation that needs the flag. **Not** a pass. |
| `ERR` | The case itself broke. A bug in the test, not necessarily in the system. |

The distinction between `FAIL` and `SKIP` is the whole point. "There was no data
to test against" and "the system did the wrong thing" must never share a
verdict, or the report stops meaning anything.

## The access matrix

`src/data/access-matrix.ts` lists all 118 routes and the access policy each one
*should* have. It was generated from the controllers and then reviewed by hand.
That two-step matters:

- `RX-O2-TC-04` asserts the running API enforces what the matrix says.
- `RX-O2-TC-12` re-extracts the decorators from source and compares them to the
  matrix, so a change to access control shows up as a failure instead of
  silently redefining what "correct" means.

If someone adds a route, TC-12 fails until the new route is reviewed and added.
That is intended.

Regenerate the starting point after adding routes:

```bash
npm run routes                     # print the extracted catalog
node scripts/gen-access-matrix.mjs <routes.json> src/data/access-matrix.ts
```

Then diff, review each change, and keep the policy you actually want.

## Why the matrix can run against a live environment

Nest runs guards before pipes and before the handler. A role that is not
permitted gets 403 on a route whose sample id does not exist — the request never
reaches the database. So the full role × route matrix runs without creating a
single row, which is why `RX-O2-TC-04` is read-only despite touching every
restricted endpoint in the API.

## Adding a case

```ts
import { defineCase, check, needs } from '../core/registry.ts';

defineCase({
  id: 'RX-O6-TC-01',
  objective: 6,
  title: 'Rider location is not exposed before Out for Delivery',
  expects: 'The location endpoint returns no position at any earlier status.',
  async run({ api, config }) {
    const token = await api.tokenFor('admin', config.accounts.admin);
    const response = await api.request('GET', `/gps/rider/${riderId}/latest`, { token });
    return [check('no position before out_for_delivery', response.status === 404)];
  },
});
```

Then import the file in `src/run.ts`. Cases self-register on import.

Call `needs('reason')` to abort as `SKIP` when a precondition is missing — never
return a failing check for "the environment had no data".
