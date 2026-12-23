"""Independent fictional thread. Score the exported PNG, including public cards."""
import io, itertools, json, random, subprocess, sys, tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops


def build(path, seed, dark, quality, scale, face):
    rng = random.Random(seed)
    bg, text, quote, muted, bubble = (
        ("#1d1d1d", "#eeeeee", "#353536", "#b8b8bb", "#484853") if dark
        else ("#ededed", "#19201f", "#dedede", "#707075", "#ffffff")
    )
    im = Image.new("RGB", (930, 6330), bg)
    draw = ImageDraw.Draw(im)
    font = "/System/Library/Fonts/" + ["Hiragino Sans GB.ttc", "STHeiti Light.ttc"][face]
    areas = {k: [] for k in ("authors", "body", "labels", "same", "others")}
    def write(x, y, s, key, n, color=muted):
        f = ImageFont.truetype(font, n)
        b = draw.textbbox((x,y), s, font=f)
        assert b[0] >= 0 and b[2] < im.width and b[3] < im.height
        draw.text((x,y), s, font=f, fill=color)
        areas[key].append(b)
        return b[2]

    names = ["柳音", "宇航员91", "倪明澄", "Jin_57", "606382", "海风-A"]
    rng.shuffle(names)
    y = 38
    for j in range(24):
        right = j % 4 == 1
        x = 816 - rng.randint(390,575) if right else 115
        a = 846 if right else 30
        same = not right and j % 3 != 2
        draw.rounded_rectangle((a,y,a+59,y+59),9,"#225992" if same else "#9c6452")
        draw.polygon([(a+6,y+45),(a+30,y+9),(a+53,y+45)],"#ebe15a" if same else "#fea58a")
        areas["same" if same else "others"].append((a,y,a+60,y+60))
        end = 817 if right else x+rng.randint(335,595)
        draw.rounded_rectangle((x,y,end,y+65),12,bubble)
        write(x+18,y+13,rng.choice(["请看附件里的报价。","好，辛苦大家！","几点到现场？","正在协调时间","明早发一版。"]), "body", 27, text)
        y += rng.randint(79,102)
        n = scale + rng.choice([-1,0,1])
        kind = (j + seed) % 8
        if kind != 7:
            draw.rounded_rectangle((x,y,end,y+2*n+39),7,quote)
        dx = x+rng.randint(12,23)
        if kind in (6,7):
            write(dx,y+8,["费用：待核对","主题：内部讨论","回复内容：已确认","状态：处理中","版本：2.08","周五 18:30"][j//4],"labels",n)
        else:
            person = names[(j+j//8)%len(names)]
            label = [person+"：","@"+person,"回复 "+person+"：",person,"「"+person+"」",person+" -"][kind]
            start = write(dx,y+8,label,"authors",n)
            below = kind == 3
            write(dx if below else start+rng.choice([4,8,15,25]), y+8+(n+9 if below else 0),
                  rng.choice(["改完了","先等一下","下周见","带两份","确认数量"]),"body",n)
        y += rng.randint(125,156)
    buf = io.BytesIO()
    im.save(buf, "JPEG", quality=quality)
    original = Image.open(buf).convert("RGB")
    original.save(path, compress_level=1)
    return original, areas


def check(exe, root, args):
    src, dst = root/"in.png", root/"out.png"
    original, areas = build(src,*args)
    answer = json.loads(subprocess.check_output([exe,src,",".join(map(str,areas["same"][0])),
                        "遮住引用昵称",dst,"--tight"],timeout=180))
    assert answer["stop"]
    with Image.open(dst) as out:
        copy = out.convert("RGB")
    dst.unlink()
    assert original.size == copy.size
    row = dict(args=args)
    for key, boxes in areas.items():
        if key == "same":
            boxes = boxes[1:]
        row[key] = len(boxes)
        if key in ("authors","same"):
            row[key+"_miss"] = sum(max(p[1] for p in copy.crop(b).getextrema()) > 0 for b in boxes)
        else:
            row[key+"_damage"] = sum(ImageChops.difference(original.crop(b),copy.crop(b)).getbbox() is not None for b in boxes)
    return row


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as td, open(sys.argv[2],"x") as log:
        for args in itertools.product(range(4),range(2),[31,67],[15,21,25],range(2)):
            print(json.dumps(check(sys.argv[1],Path(td),args)), file=log, flush=True)
