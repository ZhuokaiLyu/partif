"""Synthetic suggestion challenge. Run with a new, local test directory."""
from pathlib import Path
from io import BytesIO
import sys, subprocess
from PIL import Image, ImageDraw, ImageFont, ImageChops
import numpy as np

root = Path(sys.argv[1]).resolve()
root.mkdir()
base = Path(__file__).resolve().parent.parent
test = root / "disclosure"
subprocess.run(["swiftc", "-swift-version","5","-module-cache-path",str(root/"modules"),
                "Pixel.swift","Finish.swift","Output.swift","Check.swift","Detect.swift",
                "Localization.swift","Batch.swift","Tests/Disclosure.swift","-o", str(test)], cwd=base,check=True)
faces = "/System/Library/Fonts/Hiragino Sans GB.ttc"
cases = {}
def add(kind, name, *, pts=31, night=False, compressed=False, gap=None,
        duplicate=None, invalid=None, block=False, tiny=False, extra=False, suffix=None, custom=None):
    stem = f"{kind}-{name}"
    bg, ink = ("#19232e", "#ebedef") if night else ("#fffefd","#132f3a")
    doc = Image.new("RGB",(1260,684),bg)
    pen = ImageDraw.Draw(doc)
    font = ImageFont.truetype(faces,pts)
    def put(x,y,s,f=font):
        pen.text((x,y),s,fill=ink,font=f)
        return pen.textbbox((x,y),s,font=f)
    lines = ["发票号 INV-57383","金额 654.20 元","日期 2024-04-16"] if kind=="bill" else ["错误代码 E5412"]
    if custom is not None:
        lines = custom
    private = [put(71,30,"业务清单  /  虚构测试"),put(71,575,"地址 林湖南街九号")]
    public = []
    for i,text in enumerate(lines):
        x, y = (71 if i!=1 else 434), 160+124*i
        if invalid and i==len(lines)-1: text=invalid
        rect = put(x,y,text)
        public.append(rect)
        if i == 0 and gap is not None:
            private.append(put(rect[2]+gap,y+12 if tiny else y,suffix or ("ID 9731" if tiny else "账号 82711"),
                               ImageFont.truetype(faces,12) if tiny else font))
        if i==1: private.append(put(71,y,"内部 工单小组"))
    if duplicate: private.append(put(711,478,duplicate))
    if extra:
        # A colored marker just beyond the last printable glyph must not leak.
        x,y,r,b=public[0]
        pen.rectangle((r+1,y+6,r+3,b-4),fill="#ed4833")
        private.append((r+1,y+6,r+4,b-3))
    if compressed:
        buf=BytesIO()
        doc.save(buf,format="JPEG",quality=55)
        doc=Image.open(buf).convert("RGB")
    doc.save(root/(stem+".png"))
    cases[stem]=(public, private, block, bg, compressed)

for kind in ["bill","code"]:
    add(kind,"normal")
    add(kind,"night",night=True)
    add(kind,"compressed",compressed=True)
    add(kind,"small",pts=20)
    add(kind,"wide-gap",gap=120)
    add(kind,"close-gap",gap=9)
    add(kind,"adjacent",gap=2)
    add(kind,"tiny",gap=1,tiny=True)
    add(kind,"marker",extra=True)
    add(kind,"duplicate",duplicate="金额 654.20 元" if kind=="bill" else "错误码 E5412",block=True)
    add(kind,"missing",invalid="日期 2026-11" if kind=="bill" else "状态码 E451",block=True)
    add(kind,"invalid",invalid="日期 2025-02-29" if kind=="bill" else "错误代码 暂无",block=True)
    for suffix, gap in [("5739",14),("5739",28),("ID5739",10),("A9",18)]:
        add(kind,"neighbour-"+suffix+"-"+str(gap),gap=gap,suffix=suffix)
    add(kind,"night-tiny",night=True,pts=29,gap=3,tiny=True)
    add(kind,"large",pts=42)
    add(kind,"night-compact",night=True,pts=23)

english=["Invoice number 123456789","Amount $36.42","Date 2026-07-18"]
mandarin=["发票号码 123456789","扣款金额 36.42 元","扣款日期 2026-07-18"]
for label, group in [("en",english),("zh",mandarin)]:
    add("bill",label,custom=group)
    add("bill",label+"-double",custom=group,duplicate="金额 36 元" if label=="en" else "Amount $84.93",block=True)
    add("bill",label+"-split",custom=[group[0][:-4]+"    6789"]+group[1:],block=True)
    add("bill",label+"-date",custom=group,invalid="Date 07/08/2025",block=True)
add("code","en",custom=["Error code E407"])
add("code","en-double",custom=["Error code E407"],duplicate="错误码 E408",block=True)
add("code","en-near",custom=["Error code E407"],gap=14,suffix="73")
add("bill","en-near",custom=english,gap=12,suffix="99")
subprocess.run([str(test),str(root),*cases],check=True,timeout=240)
wrong = []
good = []
for stem,(public,private,block,bg,compressed) in cases.items():
    out = root/(stem+"-out.png")
    if not out.exists():
        print(stem,"decline")
        continue
    src = Image.open(root/(stem+".png")).convert("RGB")
    dst = Image.open(out).convert("RGB")
    assert dst.size == src.size
    diff = ImageChops.difference(src,dst)
    allowed = np.zeros((dst.height,dst.width), dtype=bool)
    flaws = []
    if block: flaws.append("ambiguous")
    for x,y,r,b in public:
        allowed[y-12:b+12,x-12:r+12]=True
        patch = src.crop((x,y,r,b))
        # Count only actual ink, excluding the bounding box's side bearings.
        mask = np.max(np.array(ImageChops.difference(patch,Image.new("RGB",patch.size,bg))),axis=2)
        if np.array(diff.crop((x,y,r,b)))[mask > (55 if compressed else 0)].any():
            flaws.append("clipped")
    if np.asarray(dst)[~allowed].any(): flaws.append("outside")
    for box in private:
        raw = src.crop(box)
        mask = np.max(np.array(ImageChops.difference(raw,Image.new("RGB",raw.size,bg))),axis=2)
        if np.asarray(dst.crop(box))[mask > 0].any(): flaws.append("adjacent")
    print(stem,flaws or "preserved")
    if flaws: wrong.append(stem)
    else: good.append(stem)
print("preserved",len(good),"declined",len(cases)-len(good)-len(wrong),"wrong",wrong)
assert not wrong and {"bill-normal","code-normal","bill-night","code-night","bill-zh","bill-en","code-en",
                      "bill-compressed","code-compressed","bill-wide-gap","code-wide-gap"}.issubset(good)
