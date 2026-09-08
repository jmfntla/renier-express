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

    # MAE in bookings/day is the headline number: it stays meaningful on the
    # closure days (Sundays and holidays) that carry a true demand of zero.
    mae = float(abs(y_true - y_pred).mean())

    # A percentage error is undefined against zero demand -- including those
    # days made the ratio explode and read as a much worse model than it is --
    # so MAPE is measured only over the days the business actually operated.
    operating = y_true > 0
    mape = (
        float((abs(y_true[operating] - y_pred[operating]) / y_true[operating]).mean())
        if operating.any()
        else 0.0
    )

    print(json.dumps({
        "success": True,
        "mape": round(mape, 4),
        "mae": round(mae, 2),
        "training_days": len(date_counts),
        "operating_days": int(operating.sum()),
        "model_path": model_path,
    }))


def predict(data_path=None, start_date=None):
    import pandas as pd
    import joblib

    models_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "models")
    model_path = os.path.join(models_dir, "prophet_model.pkl")

    if not os.path.exists(model_path):
        print(json.dumps({"success": False, "error": "Prophet model not found. Train first."}))
        return

    model = joblib.load(model_path)

    # Forecast the 14 days from `start_date` (the caller's today), NOT the 14
    # days after the last training row. The bundled dataset ends mid-2026, so
    # extending from the training data alone produced a window that had already
    # passed and every capacity lookup fell back to the static limit.
    last_trained = pd.Timestamp(model.history_dates.max()).normalize()
    start = (
        pd.Timestamp(start_date).normalize()
        if start_date
        else pd.Timestamp.today().normalize()
    )
    start = max(start, last_trained + pd.Timedelta(days=1))
    periods = int((start - last_trained).days) + 13

    future = model.make_future_dataframe(periods=periods, freq="D")
    forecast = model.predict(future)
    window = forecast[forecast["ds"] >= start].head(14)

    result = []
    for _, row in window.iterrows():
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
    # The backend runs on a clock that a simulation can shift, so it passes its
    # own "today" rather than letting this process read the system date.
    parser.add_argument("--from", dest="start_date", required=False)
    args = parser.parse_args()

    if args.mode == "train":
        if not args.input:
            print(json.dumps({"success": False, "error": "--input is required for training"}))
            sys.exit(1)
        train(args.input)
    else:
        predict(args.input, args.start_date)
