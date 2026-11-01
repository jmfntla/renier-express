# Objective verification suite

Automated tests mapped one-to-one to the research objectives.

**Start here: [OBJECTIVE-TEST-MAP.md](OBJECTIVE-TEST-MAP.md)** — every test,
grouped by the objective it serves, with what each proves and what the last run
said. Each objective then has its own document in
[`objectives/`](objectives/), and its evidence — one CSV row per individual
result — in [`objectives/data/`](objectives/data/).

Everything below is how to run it.

This is the **API layer** — the part that needs no phone and no emulator. It is
one of several layers:

| Layer | Runs | Covers |
|---|---|---|
| Backend unit specs | `cd backend && npm test` | booking validation, status rules, service logic |
| **API scenario suite** | **`cd qa && npm run qa`** | **access control, notification routing, GPS gates, verification, dashboard accuracy** |
| Device push check | `npm run push:check` | whether a push actually reaches a handset (ADB) |
| Device UI driving | `npm run ui` | reading/driving the screen by id over ADB |
| App flows (Maestro, real device) | `flows/` | the UI half of every objective — **needs Maestro installed** |
| **Python layer** | **`npm run qa:python`** | **clustering quality and route optimality, against the scripts directly** |

## Running it

```bash
cd qa
npm install
cp .env.example .env   # fill in the target and the three role accounts
npm run qa
```

The device layers are documented in
[docs/testing/DEVICE-AUTOMATION.md](../docs/testing/DEVICE-AUTOMATION.md). They
select by accessibility id rather than screen coordinates, and `npm run key-drift`
checks those selectors still match the app before a run spends time on a device.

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

## One table for the appendix

```bash
npm run qa              # API layer
npm run qa:python       # objectives 3 and 4, writes results/python.xml
npm run export-evidence # refresh objectives/data/*.csv from those two runs
npm run aggregate       # merges both into results/consolidated.md
```

`export-evidence` is what keeps the documents honest: every count quoted in
`objectives/*.md` comes from the CSVs it writes, so prose and evidence move
together or not at all.

`consolidated.md` is one row per plan case id, grouped by objective, with the
verdict and which layer produced it. Python tests carry their case id through
`@pytest.mark.case(...)` into the JUnit XML, and several tests sharing one case
collapse into a single row where the worst verdict wins — a case is met only if
everything under it held.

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

## The device layer

`npm run push:check` drives a real Android handset over ADB: it backgrounds the
app, fires a status change through the API, then polls the device's own
notification shade.

This cannot be folded into the API suite, and that is the whole point. With no
Firebase credentials the messaging client is never built, so every push is a
silent no-op while the API still answers 2xx. `GET /admin/notifications/status`
now says whether the server even tried - the script reads it before and after
the run and quotes the counters, so a FAIL names its cause instead of guessing
- but only the shade can say that a message reached the phone.

The script refuses to run against a server on `PUSH_TRANSPORT=log`: that
transport is configured and succeeds and sends nothing, so it would produce a
green server and an empty shade.

```bash
npm run push:check                        # app backgrounded
node device/push-check.mjs --state killed # app force-stopped
node device/push-check.mjs --state fore   # app in the foreground
```

It reports the in-app notification as a control. If that is missing too, the
event never fired and the push result means nothing - the script says so and
exits 2 rather than reporting a failure it cannot attribute.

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
