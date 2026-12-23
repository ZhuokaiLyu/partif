"""Generate fictitious tickets, run the AppKit test, verify actual saved pixels."""
import sys, subprocess, json
from pathlib import Path
from PIL import Image, ImageFont, ImageDraw
import numpy as np

d = Path(sys.argv[2])
d.mkdir()
font = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", 32)
im = Image.new("RGB", (1248, 476), "white")
draw = ImageDraw.Draw(im)
def add(x, y, line):
    draw.text((x, y), line, fill="#16262b", font=font)
    return draw.textbbox((x, y), line, font=font)

add(54, 25, "故障反馈    /    虚构测试")
draw.line((54, 82, 1190, 82), fill="#9DA5AA", width=2)
code = add(54, 124, "错误码 E1042")
email = add(362, 124, "邮箱 dev@example.org")
backup = add(54, 224, "邮箱 other@example.org")
nickname = add(54, 330, "代号  北岸测试组")
im.save(d / "a.png")
im_orig = im.copy()
add(900, 330, "修订")
im.save(d / "b.png")
blank = Image.new("RGB", im.size, "white")
ImageDraw.Draw(blank).text((54, 330), "代号  北岸测试组", fill="black", font=font)
blank.save(d / "c.png")
seam = Image.new("RGB", im.size, "white")
draw = ImageDraw.Draw(seam)
add(54, 28, "现场记录    /    虚构材料   16")
draw.line((54, 82, 1190, 82), fill="#9DA5AA", width=2)
left = add(54, 124, "错误码 429")
right = add(left[2] + 6, 124, "账号 member_01")
assert left[2] == 224
seam.save(d / "seam.png")
tall = Image.new("RGB", (720, 5400), "white")
draw = ImageDraw.Draw(tall)
for n in range(18):
    add(54, 300*n + 40, "虚构对话    消息 " + str(n+1))
top = add(54, 122, "邮箱 test@example.org")
tail = add(54, 5260, "引用  北岸测试组")
tall.save(d / "tall.png")
avatars = Image.new("RGB", (720, 4300), "#f7f9fb")
tile = Image.new("RGB", (72,72), "#2f7171")
ink = ImageDraw.Draw(tile)
ink.ellipse((8,8,64,64), fill="#efb548")
ink.polygon([(19,52),(34,17),(54,52)],fill="#22484a")
ink.ellipse((32,32,41,41),fill="#e5f3f2")
draw = ImageDraw.Draw(avatars)
ys = [70 + 198*i + (i%3)*8 for i in range(21)]
for i,y in enumerate(ys):
    avatars.paste(tile, (52,y))
    draw.rounded_rectangle((166,y,554,y+75),15,fill="#e2eeea")
    add(190, y+12, "测试留言  周四确认")
avatars.putpixel((88,ys[2]+36), (0,0,0))
avatars.paste(tile,(606,ys[1]))
avatars.save(d / "avatars.png")
# JPEG round-trip into PNG keeps codec noise, and lets us verify preserved
# pixels across decoders. Deliberately deselect the second suggestion.
avatars.save(d / "input.jpg",quality=43)
compressed = Image.open(d/"input.jpg").convert("RGB")
compressed.save(d/"compressed.png")
quote = Image.new("RGB", (720,4300), "#f5f5f5")
draw = ImageDraw.Draw(quote)
qnames=[]; qpublic=[]
for i in range(12):
    y = 80+i*353
    qpublic.append(add(50,y,"周四确认任务安排"))
    end = add(68,y+90,["回复 沈听雨：","顾桥：","「沈听雨」"][i%3])
    qnames.append(end)
    qpublic.append(add(end[2]+30,y+90,"收到"))
quote.save(d/"quotes.jpg",quality=53)
quoted=Image.open(d/"quotes.jpg").convert("RGB")
quoted.save(d/"quotes.png")
simple = Image.new("RGB", (720, 3900), "#f6f6f6")
for j in range(6):
    simple.paste("#456063", (54 + j%2, 92+500*j, 126 + j%2, 164+500*j))
simple.paste("#456063", (54,3110,354,3182))  # broad header
simple.paste("#456063", (54,3360,126,3390))  # short control
simple.paste("#456063", (552,3520,624,3592))  # other column
simple.save(d/"simple.png")
many=Image.new("RGB",(720,11100),"#f7f9fb")
for i in range(85): many.paste(tile,(52,70+i*130))
many.save(d/"large.png")
# The name label was detected here, but the compressed mentions below
# it were misread as ordinary prose. Keep the test source entirely local.
from chat_matrix import specimen
compact = specimen(2884, 4, d)
(d/"small.json").write_text(json.dumps(compact["hidden"][1:]))
from longshot import CASES, create
hidden,visible=create(next(c for c in CASES if c[0]=="tight"),d/"tight.png")
for idx in range(10):
    page = Image.new("RGB", (1248, 476), "white")
    draw = ImageDraw.Draw(page)
    add(54, 24, "发票号 INV-4071")
    add(54, 119, "邮箱 dev@example.org")
    add(54, 219, "姓名  北岸测试组")
    add(54, 308, "账号  演示账户")
    add(54, 400, "内部  支持小组")
    add(580, 219, "金额 268.50 元")
    add(580, 308, "日期 2026-12-18")
    add(580, 400, f"虚构示例   第 {idx+1} 份")
    page.save(d / f"repeat{idx}.png")
page.putpixel((571,209), (253,255,255))
page.save(d/"changed.png")
add(580, 24, "金额 512.00 元")
page.save(d/"duplicate.png")
# An unchanged email and error code are not proof that the rest of the
# document stayed in place. Compare the drafts, without granting approval.
mixed = []
for n in range(10):
    page = Image.new("RGB", (1248, 650), "white")
    draw = ImageDraw.Draw(page)
    offset = 32 if n == 6 else 0
    title = "错误码 E407" if n != 8 else "现场记录"
    keep = [add(54, 35+offset, title)]
    private = [add(54, 130+offset, "邮箱 dev@example.org")]
    if n == 5:
        keep.append(add(54, 224, "系统通知  已更新"))
        offset += 78
    for row, label in enumerate(["代号 北岸小组", "内部 接收人员", "组别 本地分组"]):
        y = 224+row*94+offset
        if n == 9 and row == 1:
            label += " 仅限本组内部阅览"
        private.append(add(54, y, label))
        keep.append(add(770, y, ["数量 3", "区域 东部", "版本 4"][row]))
    keep.append(add(770, 560, f"演示样本 第 {n+1} 份"))
    if n == 7:
        page = page.resize((998,520))
    page.save(d/f"mix{n}.png")
    mixed.append((keep,private))
subprocess.run([sys.argv[1], str(d)], check=True)
stats = json.loads((d/"transfer-report.json").read_text())
checked = list((d / "checked-template").glob("*.png"))
assert len(checked) == 1 and checked[0].name == "待复核-0001.png"
fixed = np.asarray(Image.open(checked[0]).convert("RGB"))
before = np.asarray(Image.open(d/"mix1.png").convert("RGB"))
keep, private = mixed[1]
assert not any(fixed[y:b,x:r].any() for x,y,r,b in private)
assert all(np.array_equal(before[y:b,x:r],fixed[y:b,x:r]) for x,y,r,b in keep)
print("PASS template writes only the matching image with intact public fields")
for method in ["fixed", "anchors", "proposed"]:
    unsafe = []
    for index in stats[method]:
        keep, private = mixed[index]
        original = np.asarray(Image.open(d/f"mix{index}.png"))
        masked = np.asarray(Image.open(d/f"trial-{method}-{index}.png").convert("RGB"))
        assert original.shape == masked.shape
        if any(masked[y:b,x:r].any() for x,y,r,b in private) or any(
                not np.array_equal(original[y:b,x:r],masked[y:b,x:r]) for x,y,r,b in keep):
            unsafe.append(index)
    print("LAYOUT",method,"tried",stats[method],"wrong",unsafe)
    if method == "proposed":
        assert not unsafe and set(range(1,5)).issubset(stats[method])
        assert not set([5,7,8,9]).intersection(stats[method])
for stem, regions in [
    ("repeat0", [(42,15,370,80), (560,201,900,286), (560,292,920,379)]),
    ("a", [(44,106,320,190)]),
]:
    src = np.asarray(Image.open(d/(stem+".png")).convert("RGB"))
    result = np.asarray(Image.open(d/("suggested-"+stem+".png")).convert("RGB"))
    outside = np.ones(src.shape[:2], dtype=bool)
    for x,y,r,b in regions:
        outside[y:b,x:r] = False
        area = src[y:b,x:r]
        ink = np.any(area < 250,axis=-1)
        assert ink.any() and np.array_equal(area[ink], result[y:b,x:r][ink]), stem
    assert not result[outside].any(), stem
print("PASS suggested fields retain all ink and no pixels outside requested areas")
for idx in range(10):
    source = np.asarray(Image.open(d/f"repeat{idx}.png"))
    saved = np.asarray(Image.open(d/f"reused/partif-manual-{idx+1:04}.png").convert("RGB"))
    assert saved.shape == source.shape and not saved[119:168,54:412].any()
    assert not saved[205:278,44:380].any() and not saved[294:370,44:380].any()
    assert not saved[392:460,44:380].any()
    assert np.array_equal(source[:,550:], saved[:,550:]) and np.array_equal(source[:77],saved[:77])
print("PASS batch 10 distinct outputs: masked fields black, retained data and sequence unchanged")
source = np.asarray(Image.open(d/"repeat0.png"))
expected = np.zeros_like(source)
for x,y,r,b in [(44,15,520,77), (570,208,920,278), (570,294,920,370)]:
    expected[y:b,x:r] = source[y:b,x:r]
assert np.array_equal(expected, np.asarray(Image.open(d/"limited/partif-manual-0001.png").convert("RGB")))
print("PASS only three selected areas survive, exact RGB across every output pixel")
for idx in range(3):
    imfile = d/(f"repeat{idx}.png" if idx<2 else "changed.png")
    inp = np.asarray(Image.open(imfile))
    out = np.asarray(Image.open(d/f"exceptions/partif-manual-{idx+1:04}.png").convert("RGB"))
    assert not out[119:168,54:412].any()
    for y0,y1 in [(208,278),(294,370)]:
        part = out[y0:y1,570:920]
        assert np.array_equal(part,inp[y0:y1,570:920]) if idx < 2 else not part.any()
print("PASS no unapproved repeated false-positive exceptions in the three saved PNGs")
one = Image.open(d / "old/partif-0001.png").convert("RGB")
two = Image.open(d / "new/partif-manual-0001.png").convert("RGB")
orig = im_orig
def crop(img, box):
    return np.asarray(img.crop(box)).astype(int)
def same(a, b, box):
    return np.abs(crop(a,box)-crop(b,box)).max() <= 2
assert not same(one, orig, code) and same(one, orig, nickname)
assert same(two, orig, code) and same(two, one, backup)
for box in (email, backup, nickname):
    area = crop(two, box)
    assert area.max() - area.min() == 0 and not same(two, orig, box)
print("PASS independent comparison: restored code, unchanged second mask, covered both emails and nickname")

split = Image.open(d / "narrow/partif-manual-0001.png").convert("RGB")
assert same(seam, split, left) and crop(split, right).max() == 0
print("PASS independent comparison: six pixel gap, public error intact and private account black")
long = Image.open(d / "chat/partif-manual-0001.png").convert("RGB")
assert long.size == tall.size and crop(long, top).max() == crop(long, tail).max() == 0
assert same(long, tall, (0, 300, 720, 5100))
print("PASS independent comparison: long image dimensions and middle intact, both ends hidden")

fixed = Image.open(d / "fixedRows/partif-manual-0001.png").convert("RGB")
source = Image.open(d / "tight.png").convert("RGB")
assert source.size == fixed.size
assert all(crop(fixed,box).max()==0 for box in hidden)
assert all(source.crop(box).tobytes()==fixed.crop(box).tobytes() for box in visible)
print("PASS independent comparison: five adjacent public rows restored, all targets black")

copy = Image.open(d / "avatarsOut/partif-manual-0001.png").convert("RGB")
assert copy.size == avatars.size
for i,y in enumerate(ys):
    rect = (52,y,124,y+72)
    if i==2:
        assert same(avatars,copy,rect)
    else:
        assert crop(copy,rect).max()==0
assert same(avatars,copy,(160,0,720,4300))
print("PASS independent comparison: 20 copies black, one-pixel variant, opposite column and all text intact")

chosen = Image.open(d/"chosen/partif-manual-0001.png").convert("RGB")
for i,y in enumerate(ys):
    b = (52,y,124,y+72)
    assert same(compressed,chosen,b) if i==2 else crop(chosen,b).max()==0
assert same(compressed,chosen,(160,0,720,4300))
print("PASS compressed thumbnails: 20 hidden, one deselected, text and opposite column untouched")
result = Image.open(d/"qout/partif-manual-0001.png").convert("RGB")
assert all(crop(result,b).max()==0 for b in qnames)
assert all(same(result,quoted,b) for b in qpublic)
print("PASS quoted senders: 12 hidden, 24 message rectangles preserved")

chat = Image.open(d/"chat.png").convert("RGB")
fixed = Image.open(d/"small-out/partif-manual-0001.png").convert("RGB")
assert fixed.size == chat.size
assert all(crop(fixed,b).max()==0 for b in compact["hidden"])
assert all(same(fixed,chat,b) for b in compact["public"]+compact["decoys"]+compact["avatars"])
print("PASS tight correction: header and 12 mentions black, public text and all icons unchanged")
