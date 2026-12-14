"""検証に合格したレベルを Flutter アプリのコース JSON に流し込む。

    python tools/build_course.py

入力（どちらも tools/v3_levels.py が生成する）:
    assets/levels/levels_v3.json   検証を通ったレベルだけが入っている
    tools/solutions_v3.json        各レベルの最短手順

出力:
    number_puzzle/assets/levels/main_course.json    アプリが読むコース定義
    number_puzzle/test/fixtures/solutions_v3.json   再生テストの期待値

レベルの追加・修正は v3_levels.py 側だけを触り、
    python tools/v3_levels.py && python tools/build_course.py
の順に流せばアプリとテストの両方が揃う。
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
APP = os.path.join(ROOT, "number_puzzle")

LEVELS_JSON = os.path.join(ROOT, "assets", "levels", "levels_v3.json")
SOLUTIONS_JSON = os.path.join(HERE, "solutions_v3.json")
OUT_COURSE = os.path.join(APP, "assets", "levels", "main_course.json")
OUT_FIXTURE = os.path.join(APP, "test", "fixtures", "solutions_v3.json")

COURSE_ID = "main"
COURSE_TITLE = "基本コース"

# ブロックの 3〜5 面目（応用 2 面とボス）の並べ替え（2026-12-14、持ち主の判断）。
# ボスが手前の応用面より易しかったブロックだけ、ソルバーの状態数
# （par+3 手までにたどる局面の数）の少ない順に並べ、いちばん広い面をボスにする。
# 面の中身・手数・ヒントの一手は面と一緒に動く。題名は「〜のボス」を 5 面目に残し、
# 元のボスの面には新しくボスになった面の題名を渡す。
#   氷   8:318k 9:57k 10:98k   → 9, 10, 8
#   √   13:109k 14:132k 15:41k → 15, 13, 14
#   !   18:238k 19:207k 20:59k → 20, 19, 18
#   入替 23:86k 24:87k 25:57k  → 25, 23, 24
#   出口 33:65k 34:90k 35:48k  → 35, 33, 34
#   範囲 38:155k 39:198k 40:99k → 40, 38, 39
# 演算子（1〜5）と回転（26〜30）はもともとボスがいちばん広いので触らない。
COURSE_ORDER = {
    # 並び位置（1 始まり）: 置く面
    8: "v3_009", 9: "v3_010", 10: "v3_008",
    13: "v3_015", 14: "v3_013", 15: "v3_014",
    18: "v3_020", 19: "v3_019", 20: "v3_018",
    23: "v3_025", 24: "v3_023", 25: "v3_024",
    33: "v3_035", 34: "v3_033", 35: "v3_034",
    38: "v3_040", 39: "v3_038", 40: "v3_039",
}
TITLE_OVERRIDES = {
    "v3_008": "氷のボス", "v3_010": "氷で運ぶ",
    "v3_014": "平方根のボス", "v3_015": "根を通す順番",
    "v3_018": "階乗のボス", "v3_020": "階乗で増やす",
    "v3_024": "入替のボス", "v3_025": "入替の使いどころ",
    "v3_034": "出口のボス", "v3_035": "三つの出口",
    "v3_039": "範囲のボス", "v3_040": "範囲を外さない",
}
# 初めて出る仕掛けの紹介（チュートリアル扱いにして、盤の上に一言を出す）。
LEVEL_OVERRIDES = {
    "v3_047": {"tutorial": True, "hint": "炎を数字に当てると一緒に消える。出口からは出せない"},
}


def apply_course_order(levels):
    by_id = {lv["levelId"]: lv for lv in levels}
    out = list(levels)
    for pos, level_id in COURSE_ORDER.items():
        out[pos - 1] = by_id[level_id]
    assert sorted(lv["levelId"] for lv in out) == sorted(by_id), "並べ替えで面が欠けた／重なった"
    result = []
    for lv in out:
        lv = dict(lv)
        if lv["levelId"] in TITLE_OVERRIDES:
            lv["title"] = TITLE_OVERRIDES[lv["levelId"]]
        lv.update(LEVEL_OVERRIDES.get(lv["levelId"], {}))
        result.append(lv)
    return result


def main():
    with open(LEVELS_JSON, encoding="utf-8") as f:
        levels = json.load(f)["levels"]
    with open(SOLUTIONS_JSON, encoding="utf-8") as f:
        solutions = json.load(f)

    # 手順が無いレベルは再生テストで検証できないので、コースにも入れない
    # （検証を通っていれば必ず手順がある。念のための保険）。
    usable = []
    dropped = []
    for lv in levels:
        actions = solutions.get(lv["levelId"], {}).get("actions")
        if not actions:
            dropped.append(lv["levelId"])
            continue
        lv = dict(lv)
        # 最初の一手だけをヒントとして埋め込む。全余裕手数ゼロ設計なので、
        # 最初の一手を間違えると詰みやすい。そこだけ救済する
        # （手順全部を埋め込むと攻略情報の丸見えになるので、それは避ける）。
        lv["hintMove"] = actions[0]
        usable.append(lv)
    if dropped:
        print(f"手順が無いため除外: {dropped}")

    usable = apply_course_order(usable)

    course = {
        "courses": [
            {
                "courseId": COURSE_ID,
                "title": COURSE_TITLE,
                "levels": usable,
            }
        ]
    }

    os.makedirs(os.path.dirname(OUT_COURSE), exist_ok=True)
    with open(OUT_COURSE, "w", encoding="utf-8") as f:
        json.dump(course, f, ensure_ascii=False, indent=2)
    print(f"書き出し: {OUT_COURSE}（{len(usable)} レベル）")

    # 再生テストの期待値は、コースに入れたレベルの分だけにそろえる
    fixture = {lv["levelId"]: solutions[lv["levelId"]] for lv in usable}
    os.makedirs(os.path.dirname(OUT_FIXTURE), exist_ok=True)
    with open(OUT_FIXTURE, "w", encoding="utf-8") as f:
        json.dump(fixture, f, ensure_ascii=False, indent=2)
    print(f"書き出し: {OUT_FIXTURE}")

    for i, lv in enumerate(usable, 1):
        print(f"  {i:>2}. {lv['levelId']}  {lv['limit']:>2}手  {lv['title']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
