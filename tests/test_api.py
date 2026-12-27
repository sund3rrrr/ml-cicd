"""Тести HTTP API prediction'у (Flask test client, модель навчається в тимчасовому каталозі)."""
import pytest
from sklearn.datasets import load_wine

import model as wine_model
from service import create_app


@pytest.fixture(scope="module")
def client(tmp_path_factory):
    model_dir = tmp_path_factory.mktemp("model")
    clf, metrics = wine_model.train(n_estimators=30)
    wine_model.save(clf, metrics, model_dir)
    return create_app(str(model_dir)).test_client()


def sample(index):
    """Справжній зразок із датасету: {ознака: значення}."""
    data = load_wine(as_frame=True)
    return data.data.iloc[index].to_dict(), int(data.target.iloc[index])


def test_health(client):
    body = client.get("/health").get_json()
    assert body["status"] == "ok"
    assert body["metrics"]["accuracy"] >= 0.9


def test_features(client):
    assert client.get("/features").get_json()["features"] == wine_model.FEATURES


@pytest.mark.parametrize("index", [0, 70, 170])  # по одному зразку кожного сорту
def test_predict_single(client, index):
    features, expected = sample(index)
    resp = client.post("/predict", json=features)
    assert resp.status_code == 200
    pred = resp.get_json()["predictions"][0]
    assert pred["sort"] == expected
    assert 0 < pred["confidence"] <= 1


def test_predict_batch(client):
    batch = [sample(i)[0] for i in (0, 70, 170)]
    preds = client.post("/predict", json=batch).get_json()["predictions"]
    assert [p["sort"] for p in preds] == [0, 1, 2]


def test_predict_missing_feature(client):
    features, _ = sample(0)
    del features["proline"]
    resp = client.post("/predict", json=features)
    assert resp.status_code == 400
    assert resp.get_json()["missing"] == ["proline"]


def test_predict_bad_body(client):
    assert client.post("/predict", data="not json", content_type="application/json").status_code == 400
    features, _ = sample(0)
    features["alcohol"] = "abc"
    assert client.post("/predict", json=features).status_code == 400
