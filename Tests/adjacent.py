"""Additional local, synthetic stress set. Invoke with a fresh folder and compiled Tests/Disclosure.swift."""

from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import sys, subprocess, hashlib
import numpy as np

root = Path(sys.argv[1])
root.mkdir()
binary = Path(sys.argv[2])
tests = {}
unique = set()
faces = [
    "Hiragino Sans GB.ttc",
    "STHeiti Medium.ttc",
    "Supplemental/Arial.ttf",
    "HelveticaNeue.ttc",
]
for n, face in enumerate(faces):
    en = n > 1
    for k in ("bill", "code"):
        extra = (
            {
                "money1": 4,
                "money2": 9,
                "units": 6,
                "day": 7,
                "invoice": 6,
                "cents": 5,
                "net": 3,
            }
            if k == "bill"
            else {"gap": 6, "tail": 9, "digit": 4, "caps": 5}
        )
        for scene in (
            "clean",
            "compact",
            "suffix",
            "digits",
            "subtext",
            "light",
            "wide",
            "other",
            "footer",
            "left",
            "dots",
            "pale_id",
            *extra,
        ):
            tag = f"{k}-f{n}-{scene}"
            im = Image.new("RGB", (1024, 522), "white")
            draw = ImageDraw.Draw(im)

            def f(pt):
                return ImageFont.truetype("/System/Library/Fonts/" + face, pt)

            def put(x, y, msg, pt=26, ink="#292e34"):
                draw.text((x, y), msg, font=f(pt), fill=ink)
                return draw.textbbox((x, y), msg, font=f(pt))

            public = []
            private = [
                put(
                    62,
                    26,
                    "Tide Studio  /  PAYMENT  72" if en else "青山设计  /  工单 72",
                    24,
                )
            ]
            texts = (
                (
                    ["Invoice number 987654322", "Amount $248", "Date 2026-11-02"]
                    if en
                    else ["发票号 INV-9655", "金额 248", "日期 2026-11-02"]
                )
                if k == "bill"
                else (["Error code E41"] if en else ["错误码 E41"])
            )
            if scene in ("money1", "money2", "net"):
                texts[1] = "Amount $471" if en else "金额 ¥471"
            if scene == "units":
                texts[1] = "Amount USD 42" if en else "金额 42 元"
            if scene == "cents":
                texts[1] = "Amount $7.5" if en else "金额 7.5"
            if scene == "day":
                texts[2] = texts[2][:-2] + "2"
            if scene == "caps":
                texts[0] = texts[0][:-3] + "E302"
            for j, t in enumerate(texts):
                x, y = 147, 141 + j * 94
                pts = 18 if scene == "compact" else 26
                if scene == "other" and j == 0:
                    t = t.replace(" ", "  ")
                rect = put(x, y, t, pts)
                public.append(rect)
                if j != (
                    0
                    if k == "code" or scene == "invoice"
                    else 2
                    if scene == "day"
                    else 1
                ):
                    continue
                a, b, c, d = rect
                if scene in extra:
                    dx = extra[scene]
                    private.append(
                        put(
                            c + dx,
                            y,
                            "8" if scene not in ("net", "tail", "caps") else "35",
                        )
                    )
                if scene == "suffix":
                    private.append(put(c + 6, y, "83"))
                if scene == "digits":
                    private.append(put(c + 11, y, "3"))
                if scene == "wide":
                    private.append(put(c + 86, y, "4681"))
                if scene == "subtext":
                    private.append(put(c + 1, y + 13, "ID7", 12))
                if scene == "light":
                    private.append(put(c + 2, y + 12, "A9", 12, "#a7a7a7"))
                if scene == "pale_id":
                    private.append(put(c, y + 11, "171", 13, "#dedede"))
                if scene == "footer":
                    private.append(put(a + 40, d + 1, "UID 8655", 12))
                if scene == "left":
                    private.append(put(a - 14, b + 4, "7", 14))
                if scene == "dots":
                    draw.rectangle((c + 1, d - 6, c + 4, d - 2), fill="#ed5735")
                    private.append((c + 1, d - 6, c + 5, d - 1))
            private.append(put(68, 448, "team-private+sample@example.org", 18))
            fingerprint = hashlib.sha256(im.tobytes()).digest()
            assert fingerprint not in unique, tag
            unique.add(fingerprint)
            im.save(root / (tag + ".png"))
            tests[tag] = public, private
subprocess.run([str(binary), str(root), *tests], check=True, timeout=400)
good, declined, bad = [], [], []
for tag, (public, private) in tests.items():
    dest = root / (tag + "-out.png")
    if not dest.exists():
        declined.append(tag)
        continue
    src = np.array(Image.open(root / (tag + ".png")).convert("RGB"))
    out = np.array(Image.open(dest).convert("RGB"))
    fail = []
    for a, b, c, d in private:
        mask = np.any(src[b:d, a:c] != 255, axis=-1)
        if np.any(out[b:d, a:c][mask]):
            fail.append("neighbour")
    for a, b, c, d in public:
        mask = np.any(src[b:d, a:c] < 236, axis=-1)
        if not np.array_equal(out[b:d, a:c][mask], src[b:d, a:c][mask]):
            fail.append("clipped")
    if fail:
        bad.append((tag, fail))
    else:
        good.append(tag)
print("ok", good)
print("declined", declined)
print("fails", bad)
print(len(tests), len(good), len(declined), len(bad))
assert not bad and len(tests) == 140
assert all(
    f"{kind}-f{face}-clean" in good for kind in ("code", "bill") for face in range(4)
)
