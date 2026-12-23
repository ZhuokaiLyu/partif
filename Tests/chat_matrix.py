"""Fictitious chat layouts. No accounts, private images or online services needed."""

import json, sys, subprocess, random, tempfile, io
from pathlib import Path
from PIL import Image, ImageFont, ImageDraw, ImageChops
from functools import lru_cache


@lru_cache(None)
def font(n):
    return ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", n)


def specimen(seed, variant, root):
    rng = random.Random(seed + 11093 * variant)
    held = seed >= 1000
    n = rng.choice([14, 17, 19, 23, 28, 32] if not held else [13, 16, 20, 24, 27, 31])
    size = rng.choice([48, 64, 76, 90, 110] if not held else [42, 51, 69, 82, 99])
    w = rng.choice([720, 828, 960, 1080])
    h = rng.choice([3380, 4826, 6600, 8350])
    q = rng.choice([32, 45, 60, 76, 92, 100] if not held else [26, 39, 52, 69, 84, 96])
    dark = seed % 2 == 1
    bg, fg, box, hint, reply = (
        ("#161819", "#eef1f0", "#2c3132", "#a2a8aa", "#222727")
        if dark
        else ("#f1f1f1", "#18222c", "#ffffff", "#7a7c80", "#e5e6e7")
    )
    im = Image.new("RGB", (w, h), bg)
    d = ImageDraw.Draw(im)
    hidden = []
    public = []
    avatars = []
    decoys = []

    def put(x, y, s, secret=False, col=fg, k=n):
        rect = d.textbbox((x, y), s, font=font(k))
        assert rect[2] < w and rect[3] < h, (s, rect)
        (hidden if secret else public).append(rect)
        d.text((x, y), s, font=font(k), fill=col)
        return rect[2]

    tile = Image.new("RGB", (size, size), rng.choice(["#18646a", "#cb6e39", "#2a407d"]))
    ink = ImageDraw.Draw(tile)
    for j in range(14):
        x, y = rng.randrange(size * 3 // 4), rng.randrange(size * 3 // 4)
        draw = ink.ellipse if (j + seed) % 3 else ink.rectangle
        draw(
            (x, y, x + size // 4, y + size // 4),
            fill=tuple(rng.randrange(256) for _ in range(3)),
        )
    alt = tile.copy()
    ImageDraw.Draw(alt).rectangle(
        (size // 4, size // 4, size // 2, size // 2), fill="white"
    )
    x0 = 52
    left = 52 + size + 42
    total = 11 if h < 4500 else 15
    name = rng.choice(
        ["林小舟", "周沐", "江晚晴"] if not held else ["杜云帆", "许荷", "白亦辰"]
    )
    put(left, 25, "姓名 " + name, True)
    for j in range(total):
        y = 120 + j * ((h - 288) // total) + rng.randrange(13)
        x = x0 + (rng.choice([-2, -1, 0, 1, 2]) if j and variant % 2 else 0)
        other = j % 5 == 2
        if j % 5 == 4:
            x = w - x0 - size
        im.paste(alt if other else tile, (x, y))
        (decoys if other or x > w // 2 else avatars).append((x, y, x + size, y + size))
        l = left if x < w // 2 else 60
        d.rounded_rectangle((l - 14, y, l + 344, y + n + 30), 14, fill=box)
        put(l, y + 12, "收到，周四确认。")
        a = y + n + 62
        if j % 4 == 3:
            put(
                l,
                a,
                rng.choice(["时间 12:30", "进度：80%", "项目：图纸", "日期：周一"]),
                col=hint,
            )
            continue
        d.rounded_rectangle((l - 12, a - 8, l + 392, a + 2 * n + 26), 8, fill=reply)
        pattern = variant % 6
        if pattern == 0:
            end = put(l, a, name + "：", True, hint)
        if pattern == 1:
            end = put(l, a, "回复 " + name + "：", True, hint)
        if pattern == 2:
            end = put(l, a, "引用 " + name, True, hint)
        if pattern == 3:
            end = put(l, a, "「" + name + "」", True, hint)
        if pattern == 4:
            end = put(l, a, "@" + name + " ", True, hint)
        if pattern == 5:
            end = put(l, a, name, True, hint)
        if pattern in (2, 5):
            put(l, a + n + 17, "请核对时间", col=hint)
        else:
            put(end + 13, a, "收到", col=hint)
    if q < 100:
        enc = io.BytesIO()
        im.save(enc, format="JPEG", quality=q)
        im = Image.open(enc).convert("RGB")
    im.save(root / "chat.png", compress_level=1)
    return dict(
        seed=seed,
        variant=variant,
        size=size,
        n=n,
        w=w,
        h=h,
        q=q,
        avatars=avatars,
        decoys=decoys,
        hidden=hidden,
        public=public,
    )


def overlap(a, b):
    return max(0, min(a[2], b[2]) - max(a[0], b[0])) * max(
        0, min(a[3], b[3]) - max(a[1], b[1])
    )


def score(items, masks, any_part=False):
    return sum(
        any(overlap(a, b) > (0 if any_part else overlap(a, a) - 1) for b in masks)
        for a in items
    )


def run(exe, mode, seed, variant, root, export=False):
    case = specimen(seed, variant, root)
    a = case["avatars"]
    output = root / "sample.png"
    args = [exe, str(root / "chat.png"), ",".join(map(str, a[0])), mode]
    raw = subprocess.run(
        args + ([str(output)] if export else []), capture_output=True, timeout=150
    )
    if raw.returncode:
        raise RuntimeError(raw.stderr[:420])
    found = json.loads(raw.stdout)
    text = found.get("text", [])
    approx = found.get("similar", [])
    row = {k: v for k, v in case.items() if isinstance(v, int)}
    row.update(
        t=len(case["hidden"]),
        hit=score(case["hidden"], text),
        over=score(case["public"], text, True),
        a=len(a) - 1,
        exact=score(a[1:], found["exact"]),
        similar=score(a[1:], approx),
        false=score(case["decoys"], approx, True),
        stop=found.get("stop"),
        ms=found["ms"],
        candidates=len(approx),
    )
    row["quote_hits"] = score(case["hidden"][1:], text)
    row["header_hits"] = score(case["hidden"][:1], text)
    row["quotes"] = len(case["hidden"]) - 1
    row["decoys"] = len(case["decoys"])
    row["public"] = len(case["public"])
    row["incomplete"] = bool(found.get("incomplete"))
    row["reject"] = bool(found.get("error"))
    # A blue hint moves the viewport; it is never a mask. Check the centre
    # of each missed target separately from complete black coverage.
    hints = found.get("hints", [])

    def points_to(hint, target):
        x = (target[0] + target[2]) / 2
        y = (target[1] + target[3]) / 2
        return hint[0] <= x < hint[2] and hint[1] <= y < hint[3]

    row["hints"] = len(hints)
    row["unrelated_hints"] = sum(
        not any(points_to(h, b) for b in case["hidden"][1:]) for h in hints
    )
    if export:
        with Image.open(output) as png, Image.open(root / "chat.png") as original:
            assert original.size == png.size
            copy = png.convert("RGB")

            def black(b):
                return max(c[1] for c in copy.crop(b).getextrema()) == 0

            def changed(b):
                return (
                    ImageChops.difference(copy.crop(b), original.crop(b)).getbbox()
                    is not None
                )

            if "ordered" in found:
                ordered = found["ordered"]
                assert sorted(ordered) == sorted(hints)
                missed = [b for b in case["hidden"][1:] if not black(b)]

                def steps(queue):
                    return max(
                        (next((i for i, h in enumerate(queue, 1) if points_to(h, b)), 0)
                         for b in missed),
                        default=0,
                    )

                front = ordered[:found["firstCount"]]
                row.update(
                    old_steps=steps(hints),
                    new_steps=steps(ordered),
                    first_group=len(front),
                    missed_in_first=sum(any(points_to(h,b) for h in front) for b in missed),
                )
            row.update(
                black_avatars=sum(map(black, a[1:])),
                black_quotes=sum(map(black, case["hidden"][1:])),
                missed_with_hint=sum(
                    not black(b) and any(points_to(h, b) for h in hints)
                    for b in case["hidden"][1:]
                ),
                damage=sum(map(changed, case["public"])),
                damaged_icons=sum(map(changed, case["decoys"])),
            )
        output.unlink()
    return row


if __name__ == "__main__":
    exe, mode, start, count, log = sys.argv[1:6]
    with tempfile.TemporaryDirectory() as td, open(log, "x") as f:
        for i in range(int(start), int(start) + int(count)):
            r = run(exe, mode, i, i % 6, Path(td), "--export" in sys.argv)
            print(json.dumps(r), file=f, flush=True)
