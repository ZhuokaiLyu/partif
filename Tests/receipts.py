"""Regression on 14 synthetic receipts. Run with path to agent and a fresh QA directory."""

import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from workflow import Agent


def font(n):
    return ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", n)


exe = Path(sys.argv[1]).resolve(strict=True)
root = Path(sys.argv[2]).resolve()
root.mkdir()
dest = root / "in"
dest.mkdir()
cases = [
    ["日期  12月18日", "金额  268.50 元", "电话  138 0000 0001"],
    ["日期  12月18日", "金额  268 元   电话  13800000002"],
    [
        "日期  12月18日",
        "金额  268.50 元",
        "电话  13800000003",
        "备用电话  021-5555-0123",
    ],
    ["日期  12月18日", "金额  268.50 元", "备注  仅限自提"],
    [
        "日期  12月18日",
        "金额  268.50 元",
        "电话  13800000005",
        "备用电话  139 0000",
        "0025",
    ],
    [
        "日期  12月18日",
        "金额  268.50 元",
        "电话  13800000006",
        "备用电话  一三九零零零零零零二六",
    ],
]
# Each phone span is independently designated from the fixture content.
targets = [
    ["138 0000 0001"],
    ["13800000002"],
    ["13800000003", "021-5555-0123"],
    [],
    ["13800000005", "139 0000", "0025"],
    ["13800000006", "一三九零零零零零零二六"],
]
extra = [
    (["日期  01月02日", "金额  126.60 元     电话  139 0000 0037"], ["139 0000 0037"]),
    (["日期  03月17日", "金额  87 元      电话  15100000081"], ["15100000081"]),
    (["日期  04月15日", "金额  93 元电话  13900000015"], ["13900000015"]),
    (["日期  04月15日", "电话  13900000016"], ["13900000016"]),
    (["金额  126 元", "电话  13900000017"], ["13900000017"]),
    (
        ["日期  04月15日", "金额  100 元    电话  13800000018 转 12"],
        ["13800000018", "12"],
    ),
    (["日期  05月22日", "金额  345.90 元", "电话  138 0000 0032"], ["138 0000 0032"]),
    (
        ["日期  06月23日", "金额  89 元   电话  13700000019", "电话  13700000029"],
        ["13700000019", "13700000029"],
    ),
]
for lines, values in extra:
    cases.append(lines)
    targets.append(values)
truth = {}
for i, lines in enumerate(cases, 1):
    a = Image.new("RGB", (720, 440), "white")
    d = ImageDraw.Draw(a)
    d.text((35, 22), f"取货单   /   虚构样例  {i:02d}", font=font(26), fill="#235E59")
    d.line((35, 78, 680, 78), "#9faeaa", 2)
    t = truth[i] = {"hide": [], "keep": []}
    for j, l in enumerate(lines):
        xy = (36, 103 + j * 65)
        f = font({7: 28, 8: 34, 13: 32}.get(i, 31))
        d.text(xy, l, font=f, fill="#192332")
        for word in targets[i - 1] + (
            [l.split("电话")[0].strip()] if l.startswith(("日期", "金额")) else []
        ):
            if word not in l:
                continue
            x = xy[0] + round(d.textlength(l[: l.index(word)], font=f))
            t["hide" if word in targets[i - 1] else "keep"].append(
                d.textbbox((x, xy[1]), word, font=f)
            )
    a.save(dest / f"{i:02d}.png")
(root / "truth.json").write_text(json.dumps(truth))
out = root / "out"
out.mkdir()
with (root / "trace.jsonl").open("w") as trace, subprocess.Popen(
    [str(exe), "--inbox", str(dest), "--outbox", str(out)],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
) as p:
    try:
        a = Agent(p, trace)
        j = a.call(
            "submit", instruction="遮住电话", keep=["日期", "金额"], selection="batch"
        )["job"]
        r = a.finish(j)
        (root / "status.json").write_text(json.dumps(r, ensure_ascii=False))
        print([(k["index"], k["state"]) for k in r["results"]])
        assert r["state"] == "partial"
        assert a.call("save", job=j)["error"] == "partial_requires_explicit_permission"
        saved = a.call("save", job=j, allow_partial=True)
        a.call("clear", job=j)
    finally:
        p.stdin.close()
        assert p.wait(timeout=15) == 0
expected_blocks = {
    4: "empty_page",
    9: "keep_conflict",
    10: "keep_missing",
    11: "keep_missing",
    12: "keep_conflict",
}
assert len(saved["results"]) == len(cases)
assert saved["saved"] == len(cases) - len(expected_blocks)
for i, record in enumerate(saved["results"], 1):
    files = list(out.glob(f"*/partif-{i:04d}.png"))
    assert record["index"] == i
    if i in expected_blocks:
        assert not files and record["state"] == expected_blocks[i], (i, record)
        print(i, record["state"])
        continue
    assert (
        len(files) == 1 and targets[i - 1] and record["state"] == "saved_for_review"
    ), (i, record)
    assert record["checks"]["preserved_rows"] >= 2
    assert len(truth[i]["hide"]) == len(targets[i - 1])
    before = np.array(Image.open(dest / f"{i:02d}.png"))
    after = np.array(Image.open(files[0]).convert("RGB"))
    assert before.shape == after.shape
    for section, boxes in truth[i].items():
        assert boxes
        for x, y, x1, y1 in boxes:
            src = before[y:y1, x:x1]
            dst = after[y:y1, x:x1]
            if section == "hide":
                assert (src < 254).any() and np.all(dst == 0), ("revealed", i)
            else:
                assert np.array_equal(src, dst), ("changed", i)
    print(i, "PASS", record["checks"])
