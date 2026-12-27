"""
Модель: визначення сорту вина за хімічним аналізом (датасет UCI Wine, scikit-learn).

Спільний модуль для навчання (train.py), сервісу prediction'у (service.py) і тестів.
"""
import json
import os

import joblib
from sklearn.datasets import load_wine
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import accuracy_score, f1_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

FEATURES = list(load_wine().feature_names)  # 13 хімічних показників
MODEL_FILE = "model.joblib"
METRICS_FILE = "metrics.json"


def train(n_estimators=100, max_depth=6, test_size=0.25, seed=42):
    """Навчає модель і повертає (модель, метрики на тестовій вибірці)."""
    data = load_wine(as_frame=True)
    x_train, x_test, y_train, y_test = train_test_split(
        data.data, data.target, test_size=test_size, random_state=seed, stratify=data.target)
    model = make_pipeline(
        StandardScaler(),
        RandomForestClassifier(n_estimators=n_estimators, max_depth=max_depth, random_state=seed),
    )
    model.fit(x_train, y_train)
    pred = model.predict(x_test)
    metrics = {
        "accuracy": round(float(accuracy_score(y_test, pred)), 4),
        "f1_macro": round(float(f1_score(y_test, pred, average="macro")), 4),
        "train_rows": len(x_train),
        "test_rows": len(x_test),
        "n_estimators": n_estimators,
        "max_depth": max_depth,
    }
    return model, metrics


def save(model, metrics, out_dir):
    """Зберігає модель і метрики в каталог out_dir."""
    os.makedirs(out_dir, exist_ok=True)
    joblib.dump(model, os.path.join(out_dir, MODEL_FILE))
    with open(os.path.join(out_dir, METRICS_FILE), "w", encoding="utf-8") as f:
        json.dump(metrics, f, ensure_ascii=False, indent=2)


def load(model_dir):
    """Завантажує модель і метрики з каталогу model_dir."""
    model = joblib.load(os.path.join(model_dir, MODEL_FILE))
    metrics_path = os.path.join(model_dir, METRICS_FILE)
    metrics = {}
    if os.path.exists(metrics_path):
        with open(metrics_path, encoding="utf-8") as f:
            metrics = json.load(f)
    return model, metrics
