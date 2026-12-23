"""Independent pattern challenge. Usage: python3 Tests/avatar_matrix.py BENCH skimage/data LOG"""

from pathlib import Path
import json, subprocess, sys, tempfile
from itertools import product
from PIL import Image, ImageDraw, ImageOps
from chat_matrix import score


def sample(source, kind, size):
    if kind in ["solid", "faint", "logo", "initial"]:
        tile = Image.new("RGB", (size, size), "#547980")
        ink = ImageDraw.Draw(tile)
        if kind != "solid":
            c = "#668990" if kind == "faint" else "#ffe990"
            ink.ellipse((size // 5, size // 5, size * 4 // 5, size * 4 // 5), fill=c)
            if kind == "initial":
                ink.rectangle(
                    (size * 2 // 5, size // 4, size * 3 // 5, size * 3 // 4),
                    fill="#547980",
                )
        return tile
    image = Image.open(source / (kind + ".png")).convert("RGB")
    if kind == "astronaut":
        image = image.crop((132, 29, 292, 189))
    return ImageOps.fit(image, (size, size), Image.Resampling.LANCZOS)


def fixture(source, work, kind, s, q, slack):
    tile = sample(source, kind, s)
    page = Image.new("RGB", (700, 4438), "#e9eaeb")
    same = []
    different = []
    edges = []
    changed = []
    other = []
    x = 34
    for i, (dy, dx) in enumerate(
        [
            (135, 0),
            (349, 0),
            (596, 1),
            (824, 2),
            (1087, 3),
            (1350, -2),
            (1649, -3),
            (1941, 0),
            (2324, 0),
            (2643, 0),
            (3025, 0),
            (3331, 0),
            (3655, 0),
            (4002, 0),
            (4258, 0),
        ]
    ):
        copy = tile.copy()
        group = same
        if i in [7, 8]:
            group = changed
            copy = copy.resize(
                (s + (1 if i == 7 else -2),) * 2, Image.Resampling.LANCZOS
            )
        if i in [9, 10, 11]:
            group = different
            # Similar but different picture. Include tiny badges and mirror twins.
            if i == 9:
                ImageDraw.Draw(copy).rectangle((0, 0, s // 8, s // 8), fill="#b80000")
            elif i == 10:
                ImageDraw.Draw(copy).rectangle(
                    (s // 4, s // 4, s // 2, s // 2), fill="#fd3842"
                )
            else:
                copy = ImageOps.mirror(tile)
                if copy.tobytes() == tile.tobytes():
                    copy = Image.new("RGB", tile.size, "#c7aaee")
        if i == 12:
            group = other
            dx = 420
        if i in [13, 14]:
            group = edges
            dy = -s // 3 if i == 13 else page.height - s * 2 // 3
        # A cropped top icon must not contaminate the selected full tile.
        if i == 13:
            assert dy + copy.height < same[0][1] - max(0, slack)
        page.paste(copy, (x + dx, dy))
        group.append(
            (
                x + dx,
                max(0, dy),
                x + dx + copy.width,
                min(page.height, dy + copy.height),
            )
        )
    path = work / "scene.jpg"
    page.save(path, quality=q)
    a, b, c, d = same[0]
    anchor = [a - slack, b - slack, c + slack, d + slack]
    return path, anchor, (same, changed, edges, different, other)


def metrics(result, targets, kind, s, q, slack):
    same, changed, edges, different, other = targets
    masks = result["similar"]
    return dict(
        kind=kind,
        s=s,
        q=q,
        slack=slack,
        t=len(same) - 1,
        hit=score(same[1:], masks),
        resize=score(changed, masks),
        edge=score(edges, masks),
        badge=score(different[:1], masks, True),
        patch=score(different[1:2], masks, True),
        mirror=score(different[2:], masks, True),
        other=score(other, masks, True),
        exact=score(same[1:], result["exact"]),
        ms=result["ms"],
        count=len(masks),
        error=result.get("error"),
    )


def test(exe, source, work, kind, s, q, slack):
    path, anchor, targets = fixture(source, work, kind, s, q, slack)
    result = json.loads(
        subprocess.check_output(
            [exe, str(path), ",".join(map(str, anchor)), "avatar"], timeout=45
        )
    )
    return metrics(result, targets, kind, s, q, slack)


def cases():
    kinds = [
        "astronaut",
        "coffee",
        "gravel",
        "horse",
        "logo",
        "initial",
        "faint",
        "solid",
    ]
    return product(kinds, [32, 46, 65, 94, 126], [22, 38, 57, 78, 93], [0, 5, -4])


if __name__ == "__main__":
    exe, source, log = sys.argv[1:4]
    with tempfile.TemporaryDirectory() as td, open(log, "x") as f:
        for args in cases():
            row = test(exe, Path(source), Path(td), *args)
            print(json.dumps(row), file=f, flush=True)
