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

- Trained models are written to `python/models/*.pkl` on retrain (git-ignored,
  regenerated — not committed).
- Training rows come from the bundled dataset seed
  (`backend/data/ai-training-seed.json`, loaded on boot by
  `AiTrainingSeederService`) plus live bookings/POD. Retrain with
  `POST /admin/ai/retrain`.
