import argparse
import json
import sys
import os
import warnings

warnings.filterwarnings("ignore")


def train(data_path):
    from prophet import Prophet
    import pandas as pd
    import joblib

    with open(data_path, "r", encoding="utf-8-sig") as f:
        rows = json.load(f)

    if not rows:
        print(json.dumps({"success": False, "error": "No training data provided"}))
        return

    date_counts = {}
    for row in rows:
        date = row.get("bookingDate", "")
        count = row.get("bookingCountForDate", 1)
        if date:
            date_counts[date] = max(date_counts.get(date, 0), count)

    if len(date_counts) < 7:
        print(json.dumps({
            "success": False,
            "error": f"Insufficient data: {len(date_counts)} unique days (minimum 7)",
        }))
        return

    df = pd.DataFrame([
        {"ds": pd.Timestamp(d), "y": float(c)}
        for d, c in sorted(date_counts.items())
    ])

    model = Prophet(
        yearly_seasonality=False,
        weekly_seasonality=True,
        daily_seasonality=False,
        changepoint_prior_scale=0.05,
    )
    model.fit(df)

    models_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "models")
    os.makedirs(models_dir, exist_ok=True)
    model_path = os.path.join(models_dir, "prophet_model.pkl")
    joblib.dump(model, model_path)

    predicted = model.predict(df)
    y_true = df["y"].values
    y_pred = predicted["yhat"].values
    mape = float((abs(y_true - y_pred) / y_true.clip(min=1)).mean())

    print(json.dumps({
        "success": True,
        "mape": round(mape, 4),
        "training_days": len(date_counts),
        "model_path": model_path,
    }))


def predict(data_path=None):
    import pandas as pd
    import joblib

    models_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "models")
    model_path = os.path.join(models_dir, "prophet_model.pkl")

    if not os.path.exists(model_path):
        print(json.dumps({"success": False, "error": "Prophet model not found. Train first."}))
        return

    model = joblib.load(model_path)

    future = model.make_future_dataframe(periods=14, freq="D")
    forecast = model.predict(future)
    last_14 = forecast.tail(14)

    result = []
    for _, row in last_14.iterrows():
        result.append({
            "date": row["ds"].strftime("%Y-%m-%d"),
            "predicted_bookings": round(max(row["yhat"], 0), 1),
            "lower": round(max(row["yhat_lower"], 0), 1),
            "upper": round(max(row["yhat_upper"], 0), 1),
        })

    print(json.dumps({"success": True, "forecast": result}))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", required=True, choices=["train", "predict"])
    parser.add_argument("--input", required=False)
    args = parser.parse_args()

    if args.mode == "train":
        if not args.input:
            print(json.dumps({"success": False, "error": "--input is required for training"}))
            sys.exit(1)
        train(args.input)
    else:
        predict(args.input)
