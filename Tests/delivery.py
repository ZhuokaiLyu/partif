"""Fictitious label checks on actual saved PNGs, independent of the OCR result."""
import json
from pathlib import Path
import subprocess
import sys
from PIL import Image, ImageDraw, ImageFont, ImageChops

cli, root = map(Path, sys.argv[1:3])
root.mkdir()
font = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", 32)
mail = "邮箱 help@example.org"
invoice = ["发票号 INV-4071", "金额 268.50 元", "日期 2026-12-18"]
cases = [
    ("错误码", ["错误码 E407"], True),
    ("错误码", ["错误码 未知"], False),
    ("错误码", ["错误码 请咨询管理员"], False),
    ("错误码", ["错误码 未知 参考编号 4301"], False),
    ("错误代码", ["错误代码：503"], True),
    ("错误码", ["E407 连接失败"], False),
    ("错误码", ["错误码：N/A"], False),
    ("错误码", ["错误码 E407", "错误码 E408"], False),
    ("错误码", ["错误码 E407", "错误代码 503"], False),
    ("错误码", ["错误码 E407", "错误码 未知"], False),
    ("错误码", ["错误码 E407", "错误码 E407"], True),
    ("错误代码", ["错误代码 503", "错误代码 503", "错误代码 503"], True),
    ("错误码", ["错误码 E407", "错误代码 E407"], False),
    ("错误码", ["错误码 E407 错误码 E407"], False),
    ("错误码", ["错误码 E407", "错误码 E407 其他编号"], False),
]
for lines, ok in [(invoice, True), (invoice[1:], False), (invoice[:2], False),
                  (invoice + ["金额 268.50 元"], False),
                  (["发票号 未知"] + invoice[1:], False),
                  ([invoice[0], "金额 未知", invoice[2]], False),
                  ([invoice[0], invoice[1], "日期 待定"], False),
                  ([invoice[0], invoice[1], "日期 2026-12"], False),
                  ([invoice[0], invoice[1], "日期 2026-02-30"], False),
                  ([invoice[0], invoice[1], "日期 2028-02-29"], True),
                  ([invoice[0], "金额 13800001234", invoice[2]], False),
                  ([invoice[0], "金额 2.3.4 元", invoice[2]], False),
                  (invoice + ["日期 待定"], False)]:
    cases.append(("发票号和金额和日期", lines, ok))

fail = []
for i, (labels, lines, ok) in enumerate(cases):
    im = Image.new("RGB", (1248, 650), "white")
    draw = ImageDraw.Draw(im)
    areas = []
    for j, text in enumerate(lines + [mail]):
        xy = (54, 52 + j * 108)
        draw.text(xy, text, font=font, fill="#16262b")
        areas.append(draw.textbbox(xy, text, font=font))
    src, dest = root / f"{i}.png", root / f"out{i}"
    im.save(src)
    before = src.read_bytes()
    request = dict(instruction="遮住邮箱，保留" + labels, inputs=[str(src)], output=str(dest))
    p = subprocess.run([str(cli.resolve())], input=json.dumps(request), capture_output=True,
                       text=True, timeout=60)
    assert src.read_bytes() == before and "help@example" not in p.stdout + p.stderr
    receipt = json.loads(p.stdout)
    item = receipt.get("results", [{}])[0]
    outputs = list(dest.glob("*.png"))
    good = (len(outputs) == 1 and p.returncode == 0 and item.get("state") == "saved_for_review"
            if ok else not outputs and p.returncode == 2 and
            item.get("state") in ("keep_missing", "keep_ambiguous", "keep_unverified", "keep_conflict"))
    if ok and good:
        if labels in ("错误码", "错误代码"):
            assert item["checks"]["preserved_rows"] == len(lines)
        after = Image.open(outputs[0]).convert("RGB")
        diff = ImageChops.difference(im, after)
        assert all(not diff.crop(box).getbbox() for box in areas[:-1])
        assert not after.crop(areas[-1]).getbbox()
    print(i, item.get("state", receipt.get("error")), "PASS" if good else "FAIL", flush=True)
    if not good:
        fail.append(i)
src, dest = root / "pages.txt", root / "pages"
src.write_text(invoice[0] + "\n" + mail + "\n" + "公开信息\n"*22
               + mail + "\n" + "\n".join(invoice[1:]) + "\n")
p = subprocess.run([str(cli.resolve())],
    input=json.dumps(dict(instruction="遮住邮箱，保留发票号和金额和日期",inputs=[str(src)],output=str(dest))),
    text=True,capture_output=True,timeout=60)
entry = json.loads(p.stdout)["results"][0]
print("separate pages",entry["state"])
assert p.returncode == 2 and entry["state"] == "keep_ambiguous" and not list(dest.glob("*.pdf"))
assert not fail, fail
