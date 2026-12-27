"""Тести моделі: якість, збереження/завантаження, навчання з командного рядка."""
import json
import os
import subprocess
import sys

import model as wine_model

APP_DIR = os.path.join(os.path.dirname(__file__), "..", "app")


def test_features_count():
    assert len(wine_model.FEATURES) == 13


def test_model_quality():
    _, metrics = wine_model.train()
    assert metrics["accuracy"] >= 0.9
    assert metrics["train_rows"] + metrics["test_rows"] == 178


def test_save_and_load(tmp_path):
    clf, metrics = wine_model.train(n_estimators=20)
    wine_model.save(clf, metrics, tmp_path)
    loaded, loaded_metrics = wine_model.load(tmp_path)
    assert loaded_metrics == metrics
    assert (loaded.predict_proba(_sample_frame()) == clf.predict_proba(_sample_frame())).all()


def test_train_cli(tmp_path):
    out = tmp_path / "model"
    subprocess.run([sys.executable, os.path.join(APP_DIR, "train.py"), "--out", str(out),
                    "--n-estimators", "10"], check=True)
    assert (out / "model.joblib").exists()
    assert json.loads((out / "metrics.json").read_text(encoding="utf-8"))["n_estimators"] == 10


def _sample_frame():
    from sklearn.datasets import load_wine

    return load_wine(as_frame=True).data.head(5)
