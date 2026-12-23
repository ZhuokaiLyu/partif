"""Paired CLI test. All files are temporary, all messages fictitious.
Usage: python3 Tests/chat_delivery.py CLI LOG [name|quote|mixed] [offset] [limit]
"""

import itertools, json, subprocess, sys, tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

patterns = [
    "{}：",
    "回复 {}：",
    "引用 {}",
    "「{}」",
    "@{} ",
    "{}",
    "回复@{}：",
    "回覆 {}：",
]
controls = [
    "进度：80%",
    "时间：12:30",
    "回复时间：今晚",
    "引用文件",
    "「操作说明」",
    "项目：山谷",
    "邮件 a@example.org",
    "回复内容：收悉",
]


def cases():
    # Vary typography, polarity and compression independently of the sender syntax.
    for variant, n, dark, quality, person, layout in itertools.product(
        range(8),
        [14, 20, 27],
        [False, True],
        [30, 54, 85],
        ["沈听雨", "顾桥"],
        ["label", "absent", "control", "spaced"],
    ):
        yield variant, n, dark, quality, person, layout


def render(tup, path):
    variant, n, dark, q, person, layout = tup
    bg, fg, grey, card = (
        ("#17191b", "#eeeff1", "#989fa2", "#292b2e")
        if dark
        else ("#f3f4f6", "#181a1c", "#737a83", "#e8eaec")
    )
    image = Image.new("RGB", (828, 5280), bg)
    draw = ImageDraw.Draw(image)
    secret = []
    public = []
    header = []

    def put(x, y, text, boxes, ink=fg, size=n):
        font = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", size)
        b = draw.textbbox((x, y), text, font=font)
        assert b[2] < image.width and b[3] < image.height
        draw.text((x, y), text, font=font, fill=ink)
        boxes.append(b)
        return b[2]

    if layout != "absent":
        put(65, 28, "姓名 " + person, header, size=28)
    put(72, 110, "邮箱 demo@example.org", header, size=26)
    for i, y in enumerate(range(248, 5180, 220)):
        x = 132 if i % 3 else 220
        draw.rounded_rectangle((x - 12, y, x + 506, y + 80), 14, fill=card)
        put(x, y + 20, "收到，周末一起核对。", public, size=24)
        if i not in [0, 4, 8, 11, 15, 19, 22]:
            put(x, y + 120, "周四确认  " + str(i + 1), public, grey)
        elif layout == "control":
            put(x, y + 120, controls[variant], public, grey)
        else:
            text = patterns[variant].format(person)
            end = put(x, y + 120, text, secret, grey)
            if variant in (2, 5):
                put(x, y + 126 + n, "稍后再看", public, grey)
            else:
                put(
                    end + (25 if layout == "spaced" else 4),
                    y + 120,
                    "稍后再看",
                    public,
                    grey,
                )
    image.save(path, quality=q)
    return secret, public, header


def evaluate(cli, tup, mode):
    with tempfile.TemporaryDirectory() as td:
        image = Path(td) / "input.jpg"
        output = Path(td) / "result"
        targets, public, header = render(tup, image)
        ask = {
            "name": "遮住姓名",
            "quote": "遮住引用昵称",
            "mixed": "遮住邮箱和引用昵称",
        }[mode]
        req = dict(instruction=ask, inputs=[str(image)], output=str(output))
        run = subprocess.run(
            [cli], input=json.dumps(req).encode(), capture_output=True, timeout=150
        )
        receipt = json.loads(run.stdout)
        assert "results" in receipt, receipt
        row = receipt["results"][0]
        saved = row["state"] == "saved_for_review"
        assert len(list(output.glob("*.png"))) == int(saved)
        r = dict(
            variant=tup[0],
            size=tup[1],
            dark=tup[2],
            q=tup[3],
            layout=tup[5],
            mode=mode,
            targets=len(targets),
            state=row["state"],
            saved=saved,
            miss=None,
            damage=None,
        )
        if saved:
            copy = Image.open(output / row["file"]).convert("RGB")
            assert copy.size == (828, 5280)

            # JPEG decoders differ. Test the all-black solid fill and preservation
            # of visible glyph contrast, never byte equality of decoded JPEG.
            def black(box):
                return max(v[1] for v in copy.crop(box).getextrema()) == 0

            r["miss"] = sum(not black(b) for b in targets)
            r["damage"] = sum(black(b) for b in public)
            if mode == "name" and tup[5] != "absent":
                r["header_miss"] = not black(header[0])
        return r


if __name__ == "__main__":
    cli, log = sys.argv[1:3]
    mode = sys.argv[3] if len(sys.argv) > 3 else "name"
    start = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    end = start + int(sys.argv[5]) if len(sys.argv) > 5 else None
    with open(log, "x") as f:
        for k, tup in enumerate(itertools.islice(cases(), start, end), start):
            print(
                json.dumps(dict(index=k, **evaluate(cli, tup, mode))),
                file=f,
                flush=True,
            )
