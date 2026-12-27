"""
Навчання моделі: python train.py --out /model [--n-estimators 100] [--max-depth 6]

Зберігає model.joblib і metrics.json у вказаний каталог.
"""
import argparse
import json

import model as wine_model


def main():
    parser = argparse.ArgumentParser(description="Навчання моделі сорту вина")
    parser.add_argument("--out", default="model", help="каталог для моделі та метрик")
    parser.add_argument("--n-estimators", type=int, default=100)
    parser.add_argument("--max-depth", type=int, default=6)
    args = parser.parse_args()

    clf, metrics = wine_model.train(args.n_estimators, args.max_depth)
    wine_model.save(clf, metrics, args.out)
    print(f"[train] модель збережено в {args.out}")
    print("[train] метрики:", json.dumps(metrics, ensure_ascii=False))


if __name__ == "__main__":
    main()
