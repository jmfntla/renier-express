# Objective Test Map — moved

The objective verification documentation now lives with the suite that produces
it, at **[`qa/OBJECTIVE-TEST-MAP.md`](../../qa/OBJECTIVE-TEST-MAP.md)**.

It moved because the documents, the tests they describe and the CSV evidence
they cite are one package. The per-objective documents reference test source by
path on almost every line, and the CSVs are generated from `qa/results/` by
`qa/scripts/export-evidence.mjs` — generated evidence sitting here while its
generator lived there was the part that did not survive contact with anyone
trying to follow it.

| What | Where |
|---|---|
| Every test, by objective | [`qa/OBJECTIVE-TEST-MAP.md`](../../qa/OBJECTIVE-TEST-MAP.md) |
| One document per objective | [`qa/objectives/`](../../qa/objectives/) |
| One CSV per objective, a row per result | [`qa/objectives/data/`](../../qa/objectives/data/) |
| How to run any of it | [`qa/README.md`](../../qa/README.md) |

The other documents in this directory — the end-to-end plan and the simulation
harness notes — are unrelated to that suite and have not moved.
