"""Cents and near-neighbour challenge. Run with new folder and Tests/Disclosure.swift binary."""
from pathlib import Path
import sys, subprocess
from PIL import Image,ImageDraw,ImageFont,ImageChops
root=Path(sys.argv[1]).resolve()
root.mkdir()
tests={}
for lang in ["en","zh"]:
    en=lang=="en"
    face="/System/Library/Fonts/"+("HelveticaNeue.ttc" if en else "Hiragino Sans GB.ttc")
    for pts in [23,27,31]:
        for i in range(16):
            stem=f"bill-{lang}-{pts}-{i}"
            page=Image.new("RGB",(1080,540),"white")
            pen=ImageDraw.Draw(page)
            def emit(x,y,s,size=pts):
                font=ImageFont.truetype(face,size)
                pen.text((x,y),s,font=font,fill="#162531")
                return pen.textbbox((x,y),s,font=font)
            private=[emit(62,435,"Notes 7881 / user@example.org",19)]
            public=[emit(62,41,"Invoice number 628366042" if en else "发票号 628366042"),
                    emit(62,302,"Date 2026-04-24" if en else "日期 2026-04-24")]
            amt=("Amount $" if en else "金额 ¥")
            whole=["16.38","118.79","214.63","63.12"][i%4]
            amount=whole if i<8 else "18.9" if i<12 else "1"
            a,b,c,d=emit(62,175,amt+amount)
            public.append((a,b,c,d))
            if i>=4:
                suffix="17" if i<8 else "5" if i<12 else "8.95"
                private.append(emit(c+[1,3,5,9][i%4],175,suffix))
            page.save(root/(stem+".png"))
            tests[stem]=public,private,i
subprocess.run([sys.argv[2],str(root),*tests],check=True,timeout=240)
bad=[]
good=[]
for stem,(public,private,i) in tests.items():
    path=root/(stem+"-out.png")
    if not path.exists():continue
    src=Image.open(root/(stem+".png")).convert("RGB")
    out=Image.open(path).convert("RGB")
    diff=ImageChops.difference(src,out)
    if any(out.crop(b).getbbox() for b in private) or any(diff.crop(b).getbbox() for b in public):
        bad.append(stem)
    else: good.append(stem)
print("passed pixel checks",good)
print("total",len(tests),"correct",len(good),"manual",len(tests)-len(good)-len(bad),"incorrect",bad)
assert len(tests) == 96 and not bad
