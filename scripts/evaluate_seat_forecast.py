"""좌석 사용률 예측 모델을 날짜 순서대로 학습하고 검증한다.

매일 그 전날까지의 기록만으로 학습해 다음을 평가한다.
- 30분 뒤와 1시간 뒤 사용률
- 6시간 안에 사용률 80%에 도달하는 시각

필요 패키지: numpy, pandas, scikit-learn
실행: python scripts/evaluate_seat_forecast.py build/seats.csv
"""

import sys

import numpy as np
import pandas as pd
from sklearn.ensemble import HistGradientBoostingRegressor

# 사용률로 추정한 기간이다. 실제 학사일정으로 바꾸고 새 시험기간을 추가한다.
EXAM_PERIODS = [("2026-12-07", "2026-12-14")]
TEST_START = "2026-11-09"
FULL = 80
HORIZONS = range(1, 13)  # 30분 단위, 최대 6시간
FEATURES = [
    "room", "laptop", "current", "change_30m", "change_60m",
    "other_rooms", "hour", "weekday", "steps", "exam",
]
METHODS = ["현재값 유지", "평소 변화량", "모델"]


def load(path):
    """열람실별 30분 간격 사용률(%) 표를 만든다."""
    data = pd.read_csv(path)
    data["time"] = (
        pd.to_datetime(data["slot"], utc=True)
        .dt.tz_convert("Asia/Seoul").dt.tz_localize(None)
    )
    data = data[data["time"].dt.minute.isin([0, 30])]
    data["key"] = data["location"] + " " + data["room"]
    data["rate"] = 100 * data["used"] / data["total"]
    table = data.pivot(index="time", columns="key", values="rate").asfreq("30min")
    return table.loc[:, table.max() > 0]  # 사용 기록이 전혀 없는 열람실 제외


def build_samples(table):
    frames = []
    for index, key in enumerate(table.columns):
        rate = table[key]
        others = [c for c in table.columns if c != key and c.split()[0] == key.split()[0]]
        for steps in HORIZONS:
            frames.append(pd.DataFrame({
                "time": table.index,
                "room": index,
                "laptop": int("노트북" in key),
                "current": rate.values,
                "change_30m": (rate - rate.shift(1)).values,
                "change_60m": (rate - rate.shift(2)).values,
                "other_rooms": table[others].mean(axis=1).values if others else np.nan,
                "steps": steps,
                "actual": rate.shift(-steps).values,
            }))
    samples = pd.concat(frames, ignore_index=True)
    samples["day"] = samples["time"].dt.normalize()
    samples["hour"] = samples["time"].dt.hour + samples["time"].dt.minute / 60
    samples["weekday"] = samples["time"].dt.dayofweek
    samples["weekend"] = samples["weekday"] > 4
    samples["exam"] = 0
    for start, end in EXAM_PERIODS:
        samples.loc[samples["day"].between(start, end), "exam"] = 1
    samples["target_time"] = samples["time"] + pd.to_timedelta(samples["steps"] * 30, unit="min")
    samples["change"] = samples["actual"] - samples["current"]
    return samples[samples["hour"].between(8, 22)].dropna(subset=["current", "actual"])


def usual_change(train, test):
    """최근 평일 또는 주말 10일의 같은 시각 평균 변화량."""
    days = train[["weekend", "day"]].drop_duplicates().sort_values("day")
    recent = train.merge(days.groupby("weekend").tail(10), on=["weekend", "day"])
    keys = ["room", "weekend", "hour", "steps"]
    mean = recent.groupby(keys)["change"].mean().rename("usual")
    return test.join(mean, on=keys)["usual"].fillna(0)


def train_model(train):
    model = HistGradientBoostingRegressor(
        max_iter=200, learning_rate=0.06, min_samples_leaf=40, l2_regularization=1,
        categorical_features=[FEATURES.index("room")],
        # 다른 조건이 같으면 시험기간에 덜 붐빈다고 예측하지 않는다.
        monotonic_cst=[int(name == "exam") for name in FEATURES],
        early_stopping=False, random_state=0,
    )
    return model.fit(train[FEATURES], train["change"])


def walk_forward(samples):
    results = []
    for day in sorted(samples.loc[samples["day"] >= TEST_START, "day"].unique()):
        train = samples[samples["target_time"] < day]
        test = samples[samples["day"] == day].copy()
        test["현재값 유지"] = test["current"]
        test["평소 변화량"] = (test["current"] + usual_change(train, test)).clip(0, 100)
        test["모델"] = (test["current"] + train_model(train).predict(test[FEATURES])).clip(0, 100)
        results.append(test)
    return pd.concat(results)


def report_rates(results):
    daytime = results[(results["laptop"] == 1) & results["hour"].between(9, 20)]
    for steps in (1, 2):
        print(f"\n[{steps * 30}분 뒤 사용률] 노트북열람실 09~20시")
        for exam, rows in daytime[daytime["steps"] == steps].groupby("exam"):
            print(f"  {'시험기간' if exam else '그 외'} ({len(rows)}건)")
            for method in METHODS:
                error = (rows[method] - rows["actual"]).abs()
                print(f"    {method}: 평균 오차 {error.mean():.2f}%p, 10%p 초과 {(error > 10).mean():.1%}")


def report_full(results):
    print(f"\n[{FULL}% 도달 시각] 노트북열람실 09~14시 정시 예측")
    rows = results[
        (results["laptop"] == 1) & results["hour"].isin(range(9, 15)) & (results["current"] < FULL)
    ].sort_values("steps")
    rows = rows[rows.groupby(["time", "room"])["steps"].transform("size") == len(HORIZONS)]

    def first_full(column):
        return rows[rows[column] >= FULL].groupby(["time", "room"])["steps"].first() * 30

    actual = first_full("actual")
    print(f"  실제 도달 {len(actual)}건")
    for method in METHODS[1:]:
        predicted = first_full(method)
        hit = predicted.index.intersection(actual.index)
        error = (predicted[hit] - actual[hit]).abs()
        print(f"    {method}: 알림 {len(predicted)}건, 맞음 {len(hit)}건, 놓침 {len(actual) - len(hit)}건, "
              f"시각 오차 30분 이내 {(error <= 30).sum()}건")


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    results = walk_forward(build_samples(load(sys.argv[1])))
    report_rates(results)
    report_full(results)


if __name__ == "__main__":
    main()
