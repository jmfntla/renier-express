import argparse
import json
import sys
import os
import warnings

warnings.filterwarnings("ignore")


FEATURE_KEYS = [
    "distanceKm",
    "dayOfWeek",
    "hourOfDay",
    "areaCluster",
    "batchSize",
    "stopSequencePosition",
]
TARGET_KEY = "actualDeliveryDurationMinutes"


def train(data_path):
    import numpy as np
    from xgboost import XGBRegressor
    import joblib

    with open(data_path, "r", encoding="utf-8-sig") as f:
        rows = json.load(f)

    valid = [r for r in rows if r.get(TARGET_KEY) is not None and r[TARGET_KEY] > 0]

    if len(valid) < 10:
        print(json.dumps({
            "success": False,
            "error": f"Insufficient data: {len(valid)} rows with delivery duration (minimum 10)",
        }))
        return

    X = np.array([[float(r.get(k, 0) or 0) for k in FEATURE_KEYS] for r in valid])
    y = np.array([float(r[TARGET_KEY]) for r in valid])

    model = XGBRegressor(
        n_estimators=100,
        max_depth=4,
        learning_rate=0.1,
        random_state=42,
    )
    model.fit(X, y)

    models_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "models")
    os.makedirs(models_dir, exist_ok=True)
    model_path = os.path.join(models_dir, "xgboost_model.pkl")
    joblib.dump(model, model_path)

    y_pred = model.predict(X)
    mae = float(np.mean(np.abs(y - y_pred)))
    within_30 = float(np.mean(np.abs(y - y_pred) <= 30))

    print(json.dumps({
        "success": True,
        "mae": round(mae, 2),
        "within_30min_pct": round(within_30, 4),
        "training_rows": len(valid),
        "model_path": model_path,
    }))


def predict(data_path):
    import numpy as np
    import joblib

    models_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "models")
    model_path = os.path.join(models_dir, "xgboost_model.pkl")

    if not os.path.exists(model_path):
        print(json.dumps({"success": False, "error": "XGBoost model not found. Train first."}))
        return

    model = joblib.load(model_path)

    with open(data_path, "r", encoding="utf-8-sig") as f:
        features = json.load(f)

    X = np.array([[float(features.get(k, 0) or 0) for k in FEATURE_KEYS]])
    pred = model.predict(X)
    estimated_minutes = max(round(float(pred[0]), 1), 5)

    print(json.dumps({
        "success": True,
        "estimated_minutes": estimated_minutes,
    }))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", required=True, choices=["train", "predict"])
    parser.add_argument("--input", required=True)
    args = parser.parse_args()

    if args.mode == "train":
        train(args.input)
    else:
        predict(args.input)
