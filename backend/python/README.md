# Python ML runtime (Prophet + XGBoost)

The NestJS backend shells out to these scripts via `AiService.runPython()`:

- `forecast.py` — Prophet demand forecasting (`--mode train|predict`)
- `estimate.py` — XGBoost ETA regression (`--mode train|predict`)
- `cluster.py` / `optimize.py` — DBSCAN + OR-Tools (separate features)

Scripts are resolved from the backend **cwd**, so always run the backend from
`backend/`.

## Setup

### Python 3.11–3.12 (deployment target)

```bash
pip install -r requirements.txt
```

### Python 3.14 (local dev — several pinned wheels don't exist for cp314)

Prophet 1.1.6 fails Stan init on 3.14, and pandas 2.3.0 / numpy 2.4.4 have no
cp314 wheels. Use the locked set into a venv and point the backend at it:

```bash
python -m venv .venv
./.venv/Scripts/python -m pip install -r requirements-lock-py314.txt
```

Then set `PYTHON_BIN` in `backend/.env` to the venv interpreter:

```
PYTHON_BIN=python/.venv/Scripts/python.exe
```

`PYTHON_BIN` (read in `ai.service.ts`) overrides the default `python`/`python3`.

## Models & data

Training rows come from the bundled dataset (`backend/data/deliveries_geo.json`,
expanded and loaded on first boot by `AiTrainingSeederService`) plus live
bookings/POD writes. `POST /admin/ai/retrain` retrains on demand, and
`maybeRetrainOnDataGrowth` retrains automatically once enough new rows land.

### The bundled dataset

A column-oriented year of operations (2025-07-01 → 2026-06-30): 6,806
deliveries plus a 365-day calendar. The calendar matters — 66 of those days are
closures (52 of them Sundays). They are seeded as rows with a booking count of
zero and no delivery duration, so Prophet learns the closure pattern while the
XGBoost trainer (which needs a positive target) skips them. Without them
Prophet saw a gap rather than a zero and forecast Sunday as the *busiest* day of
the week.

### Surviving a deploy

`python/models/*.pkl` lives on the container's ephemeral disk and is
git-ignored, so a redeploy starts with nothing. Two mechanisms cover that, in
this order (`AiBootstrapService`):

1. **Object storage** — after every successful retrain `ModelStorageService`
   mirrors each artifact to the app's S3-compatible bucket under `ml-models/`,
   and restores it on boot. This is what carries forward accuracy learned from
   real deliveries. Requires `S3_BUCKET`; without it the step is a no-op.
2. **Bootstrap training** — anything still missing after the restore is trained
   from the seeded dataset, in the background, before the first request needs
   it. This needs no infrastructure at all, so a deployment is never left
   serving the static fallback because a model went missing.

Because of (2) a fresh environment comes up already trained: there is no
"collecting data" phase, and the admin AI screen shows a model as `active`,
`training` (briefly, on boot) or `disabled` (admin kill-switch). Predictions
are gated on the artifact actually being present, not on the enabled flag
alone.
