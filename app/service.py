"""
HTTP API prediction'у сорту вина (Flask).

  GET  /health    стан сервісу і метрики завантаженої моделі
  GET  /features  список ознак, які треба передати
  POST /predict   {"alcohol": 13.9, ..., "proline": 1150} або список таких об'єктів
"""
import os

import pandas as pd
from flask import Flask, jsonify, request

import model as wine_model

MODEL_DIR = os.getenv("MODEL_DIR", "/model")
VERSION = os.getenv("APP_VERSION", "dev")


def create_app(model_dir=MODEL_DIR):
    app = Flask(__name__)
    app.json.ensure_ascii = False
    clf, metrics = wine_model.load(model_dir)

    @app.get("/health")
    def health():
        return jsonify(status="ok", version=VERSION, model_dir=model_dir, metrics=metrics)

    @app.get("/features")
    def features():
        return jsonify(features=wine_model.FEATURES)

    @app.post("/predict")
    def predict():
        payload = request.get_json(silent=True)
        samples = payload if isinstance(payload, list) else [payload]
        if not samples or not all(isinstance(s, dict) for s in samples):
            return jsonify(error="body must be a JSON object or a list of objects"), 400
        missing = sorted({f for s in samples for f in wine_model.FEATURES if f not in s})
        if missing:
            return jsonify(error="missing features", missing=missing), 400
        try:
            rows = [[float(s[f]) for f in wine_model.FEATURES] for s in samples]
        except (TypeError, ValueError):
            return jsonify(error="all features must be numbers"), 400
        proba = clf.predict_proba(pd.DataFrame(rows, columns=wine_model.FEATURES))
        result = [{"sort": int(p.argmax()), "confidence": round(float(p.max()), 3)} for p in proba]
        return jsonify(predictions=result)

    return app


if __name__ == "__main__":
    create_app().run(host="0.0.0.0", port=int(os.getenv("PORT", "8000")))
