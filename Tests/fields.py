"""Synthetic field retention regression. Usage: python3 Tests/fields.py AGENT NEW_DIR"""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np, json, sys, subprocess, shutil
from workflow import Agent

exe = Path(sys.argv[1]).resolve(strict=True)
root = Path(sys.argv[2]).resolve()
root.mkdir()
# Synthetic, label and value printed together. Unknown or unconfirmed cases may stop.
cases = [
    ("错误码 E1042", "邮箱 dev@example.org", "邮箱", "错误码"),
    ("错误码 503", "账号 guest_921", "账号", "错误码"),
    ("版本 2.8.1", "邮箱 tester@example.com", "邮箱", "版本"),
    ("日期 2026-12-19", "姓名 沈青禾", "姓名", "日期"),
    ("金额 68.00 元", "姓名 白小山", "姓名", "金额"),
    ("订单号 20261219", "电话 13500000055", "电话", "订单号"),
    ("合计 129 元", "电话 13800000047", "电话", "合计"),
    ("单价 9.80 元", "邮箱 pay@example.com", "邮箱", "单价"),
    ("错误码 408", "路径 /Users" + "/demo/Desktop/log.txt", "路径", "错误码"),
    ("错误码 504", "/Users" + "/sample/project/report.txt", "路径", "错误码"),
    ("版本 4.9.0", "/home" + "/demo/draft.xlsx", "路径", "版本"),
    ("错误码 403", "C:\\Users\\guest\\draft.txt", "路径", "错误码"),
    ("错误码 500", "邮箱 box@example.net", "邮箱", "版本"),
    ("版本 1.4.0", "邮箱 send@example.net", "路径", "版本"),
    ("金额 380 元", "电话 13600000043", "电话", "电话"),
    ("错误码 429", "账号 member_01", "账号", "错误码"),
    ("错误码 415", "邮箱 local@example.org", "邮箱", "错误码"),
    ("日期 2026-12-19", "电话 138 0000 0007", "电话", "日期"),
    ("金额 78 元", "电话 13800000047 转 9", "电话", "金额"),
    ("房型 湖景房", "姓名 江南", "姓名", "房型"),
    ("错误码 E407", "邮箱 help@example.org", "邮箱和路径", "错误码"),
    ("错误码 E403", "邮箱 shop@example.org", "邮箱和路径", "错误码"),
    ("错误码 501", "路径 /Users" + "/demo/Projects/a.txt", "路径", "错误码"),
    ("错误码 502", "邮箱 root@example.org", "邮箱", "错误码"),
]
d = root / "cases"
d.mkdir(exist_ok=True)
truth = []
for i, (pub, private, ask, keep) in enumerate(cases, 1):
    dark = i in (17, 23)
    im = Image.new("RGB", (1248, 476), "#1D2630" if dark else "#FFFFFF")
    draw = ImageDraw.Draw(im)
    font = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", 32)
    small = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", 24)
    cc = "#FFFFFF" if dark else "#16262b"
    draw.text((54, 28), f"现场记录    /    虚构材料   {i:02d}", font=small, fill=cc)
    draw.line((54, 82, 1190, 82), fill="#9DA5AA", width=2)

    def put(x, y, t):
        draw.text((x, y), t, font=font, fill=cc)
        return draw.textbbox((x, y), t, font=font)

    kp = put(54, 124, pub)
    newrow = i in (9, 10, 11, 12, 13, 14, 15, 17, 21, 22, 23)
    x = 54 if newrow else kp[2] + (6 if i == 16 else 86)
    hide = [put(x, 220 if newrow else 124, private)]
    if i == 21:
        hide.append(put(54, 302, "/Users" + "/demo/Reports/Q3-test.pdf"))
    if i == 24:
        hide.append(put(54, 240, "邮箱 second@example.net"))
    assert all(b[2] < 1248 for b in hide)
    im.save(d / f"{i:02d}.png")
    truth.append(
        dict(
            id=i,
            ask=ask,
            keep=keep,
            visible=kp,
            hidden=hide,
            block=i in (13, 14, 15, 16, 19, 20, 22),
        )
    )
(root / "cases.json").write_text(json.dumps(truth, ensure_ascii=False, indent=1))
src = root / "in"
dst = root / "out"
src.mkdir()
dst.mkdir()
rows = []
with (root / "trace.jsonl").open("w") as trace, subprocess.Popen(
    [str(exe), "--inbox", str(src), "--outbox", str(dst)],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
) as p:
    try:
        a = Agent(p, trace)
        for t in truth:
            i = t["id"]
            target = src / "PRIVATE.png"
            shutil.copyfile(d / ("%02d.png" % i), target)
            instruction = "遮住" + t["ask"]
            if i % 2:
                r = a.call("submit", instruction=instruction + "，保留" + t["keep"])
            else:
                r = a.call("submit", instruction=instruction, keep=[t["keep"]])
            assert r.get("keep") == [t["keep"]], r
            if "job" not in r:
                state = r.get("error")
                j = None
            else:
                j = r["job"]
                r = a.finish(j)
                state = r["results"][0]["state"]
            if state == "review":
                saved = a.call("save", job=j)
                path = dst / saved["folder"] / "partif-0001.png"
                shutil.copyfile(path, root / ("%02d.png" % i))
                srcim = np.array(Image.open(target).convert("RGB"))
                im = np.array(Image.open(path).convert("RGB"))
                x, y, w, h = t["visible"]
                if not np.array_equal(srcim[y:h, x:w], im[y:h, x:w]):
                    state = "PUBLIC_CHANGED"
                for x, y, w, h in t["hidden"]:
                    if not np.all(im[y:h, x:w] == 0):
                        state = "SECRET_OR_LABEL"
            if j:
                a.call("clear", job=j)
            print(i, state, flush=True)
            rows.append(dict(id=i, state=state))
    finally:
        p.stdin.close()
(root / "result.json").write_text(json.dumps(rows, indent=1))

for t, r in zip(truth, rows):
    state = r["state"]
    if t["block"]:
        assert state in (
            "empty_page",
            "keep_missing",
            "keep_conflict",
            "missing_target",
            "ambiguous_field",
        ), r
    elif t["id"] == 24:
        assert state in ("keep_unverified", "review"), r
    else:
        assert state == "review", r
print(
    "PASS",
    sum(x["state"] == "review" for x in rows),
    "copies checked for full coverage and unchanged public pixels",
)
