"""Fictional multi-sender conversations with no 'name' field.
The test-only bench accepts every proposal. Never used by the app or agent.
"""

import io, itertools, json, subprocess, sys, tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops
from chat_matrix import score


def samples(held):
    # New names, a different font and new point sizes for held-out evaluation.
    groups = (
        ("江岚", "李秋白", "张又宁"),
        ("Echo_21", "mio.L", "YING8"),
        ("小梨-7", "北川9号", "K君"),
        ("219375", "870032", "431098"),
    )
    if held:
        groups = (
            ("夏青禾", "郎月", "林榆声"),
            ("sloane.3", "Will_42", "An-G"),
            ("猫仔7", "3月兔", "安妮-K"),
            ("682420", "513827", "200186"),
        )
    designs = ["colon", "reply", "quote", "brackets", "mention", "bare", "qq", "dash"]
    for style, group, n, dark, q, gap in itertools.product(
        designs,
        range(len(groups)),
        [13, 19, 26] if held else [16, 24],
        [False, True],
        [24, 49, 76] if held else [42],
        [5, 21] if held else [13],
    ):
        yield style, group, groups[group], n, dark, q, gap


def create(args, held, path):
    style, group, names, n, dark, q, gap = args
    bg, fg, muted, card = (
        ("#141519", "#ffffff", "#b2b4ba", "#27292d")
        if dark
        else ("#f8f9fa", "#181818", "#757880", "#e8eaed")
    )
    image = Image.new("RGB", (828, 7620), bg)
    d = ImageDraw.Draw(image)
    face = "/System/Library/Fonts/" + (
        "STHeiti Medium.ttc" if held else "Hiragino Sans GB.ttc"
    )
    small = ImageFont.truetype(face, n)
    normal = ImageFont.truetype(face, 25)
    senders = []
    public = []
    labels = []
    icons = []
    others = []

    def put(x, y, s, t, colour=muted, font=small):
        b = d.textbbox((x, y), s, font=font)
        assert b[2] < 828 and b[3] < 7620
        t.append(b)
        d.text((x, y), s, font=font, fill=colour)
        return b[2]

    for i in range(30):
        x = 126 if i % 5 != 4 else 253
        y = 61 + i * 251 + (i * 13) % 17
        other = i % 4 == 2
        a = 40 if x == 126 else 720
        d.rounded_rectangle(
            (a, y, a + 63, y + 63), 12, fill="#435066" if other else "#497e74"
        )
        d.ellipse(
            (a + 13, y + 15, a + 54, y + 50), fill="#ffbf49" if other else "#b8dcee"
        )
        (others if other or a > 400 else icons).append((a, y, a + 64, y + 64))
        d.rounded_rectangle((x - 6, y, x + 450, y + 59), 10, fill=card)
        put(
            x + 13,
            y + 13,
            ["收到，谢谢。", "下一步再讨论", "给大家看个图", "周末确认安排"][i % 4],
            public,
            fg,
            normal,
        )
        if i % 4 == 1:
            put(
                x,
                y + 84,
                [
                    "项目：说明",
                    "版本：4.1",
                    "12:30",
                    "时间：周六",
                    "已读",
                    "金额：920",
                    "进度：85%",
                    "回复内容：收到",
                ][i // 4],
                labels,
            )
            continue
        y += 91
        d.rounded_rectangle((x, y - 6, x + 468, y + 2 * n + 29), 9, fill=card)
        if style == "qq":
            d.rectangle((x + 2, y - 1, x + 5, y + 2 * n + 14), fill=muted)
        x += 15
        author = names[i % len(names)]
        prefix = dict(
            colon=author + "：",
            reply="回复 " + author + "：",
            quote="引用 " + author,
            brackets="「" + author + "」",
            mention="@" + author,
            bare=author,
            qq=author,
            dash=author + " -",
        )[style]
        end = put(x, y, prefix, senders)
        message = ["可以吗", "二楼见", "本周定稿", "明天再看", "我来处理"][i % 5]
        if style in ("bare", "qq", "quote"):
            put(x, y + n + 10, message, public)
        else:
            put(end + gap, y, message, public)
    buf = io.BytesIO()
    image.save(buf, format="JPEG", quality=q)
    image = Image.open(buf).convert("RGB")
    image.save(path, compress_level=1)
    return image, senders, public, labels, icons, others


def check(exe, args, held, root):
    src = root / "source.png"
    target = root / "copy.png"
    original, senders, public, labels, icons, others = create(args, held, src)
    answer = json.loads(
        subprocess.check_output(
            [exe, str(src), ",".join(map(str, icons[0])), "遮住引用昵称", str(target)]
            + (["--tight"] if "--tight" in sys.argv else []),
            timeout=180,
        )
    )
    with Image.open(target) as png:
        copy = png.convert("RGB")
    target.unlink()
    assert copy.size == original.size

    def black(b):
        return max(c[1] for c in copy.crop(b).getextrema()) == 0

    def changed(b):
        return (
            ImageChops.difference(copy.crop(b), original.crop(b)).getbbox() is not None
        )

    style, group, names, n, dark, q, gap = args
    return dict(
        style=style,
        group=group,
        n=n,
        dark=dark,
        q=q,
        gap=gap,
        senders=len(senders),
        hit=sum(map(black, senders)),
        rough=score(senders, answer["text"], True),
        public=len(public),
        damage=sum(map(changed, public)),
        labels=len(labels),
        false=sum(map(changed, labels)),
        icons=len(icons) - 1,
        found=sum(map(black, icons[1:])),
        other=sum(map(changed, others)),
    )


if __name__ == "__main__":
    exe, log = sys.argv[1:3]
    held = "--held" in sys.argv
    with tempfile.TemporaryDirectory() as td, open(log, "x") as f:
        for args in samples(held):
            print(json.dumps(check(exe, args, held, Path(td))), file=f, flush=True)
