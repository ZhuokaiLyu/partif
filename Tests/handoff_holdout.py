"""Freeze the layout matrix before first use. G files contain invented examples only."""
import json, sys, subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops

root = Path(sys.argv[1])
base = root / "challenge"
base.mkdir()
layouts = ["compact","inverted","english","spaced","side","retina"]
variants = ["valid","order","ticket","foreign","internal","mobile","unmarked","context"]
truth, labels = {}, {}
number = 0
for layout in layouts:
    en = layout == "english"
    dark = layout == "inverted"
    for variant in variants:
        number += 1
        group = f"G{number:02}"
        here = base/group
        here.mkdir()
        labels[group] = (layout,variant)
        for i,k in enumerate([0,2,1] if variant == "order" else [0,1,2]):
            width,sz = {"compact":(820,23),"retina":(1820,45),"english":(1050,33),
                        "spaced":(1275,36),"inverted":(1200,32),"side":(1390,35)}[layout]
            font = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc",sz)
            width += (k*47)
            box = Image.new("RGB",(width,sz*19+k*13),"#18212c" if dark else "#ffffff")
            pen = ImageDraw.Draw(box)
            bad = variant == "foreign" and k == 1
            context = (["Export settings","Saving draft","Export failed"] if en else
                       ["导出设置","保存草稿中","导出失败"])[k]
            if variant == "context" and k == 2: context = "Success" if en else "导出成功"
            ticket = ("Ticket ID: " if en else "工单编号  ") + ("AX-395" if k == 1 and variant=="ticket" else "AX-372")
            brand = ("Briar" if bad else "Juniper") if en else ("西山" if bad else "南港")
            label,value = ([("Version","3.8.4"),("Time","09:18:47"),("Error code","R291")] if en else
                           [("版本号","3.8.4"),("时间","09:18:47"),("错误代码","R291")])[k]
            mail = "dev@example.org"
            items = [(brand+"   /   "+context,False),
                     (ticket,False),(label+" : "+value,False),(mail,True)]
            if k == 1:
                if variant == "mobile": items.append(("电话 13900004567",True))
                if variant == "internal": items.append(("Internal only: Sorrel" if en else "仅供内部  试点数据",True))
                if variant == "unmarked": items.append(("Oregano" if en else "五月专案",True))
            if layout == "side": items[2],items[3] = items[3],items[2]
            truth[group,i] = []
            for j,(line,secret) in enumerate(items):
                x = (width//2 if layout == "side" and j in (2,3) else 51) + k*6
                y = sz*(1+j*3)
                if layout == "spaced" and j == 2: line = label
                pen.text((x,y),line,font=font,fill="#e8e9ee" if dark else "#152530")
                truth[group,i].append((pen.textbbox((x,y),line,font=font),secret))
                if layout == "spaced" and j == 2:
                    pen.text((x,y+sz+8),value,font=font,fill="#152530")
                    truth[group,i].append((pen.textbbox((x,y+sz+8),value,font=font),False))
            box.save(here/f"{i+1}.png")
with (root/"challenge.log").open("w") as out:
    subprocess.run([root/"handoff",root,"--challenge"],stdout=out,check=True,timeout=2400)
methods = ["email","email-guided","standard","standard-guided","common","with-term"]
results = []
for group,(layout,variant) in labels.items():
    for method in methods:
        folder = base/group
        leaks,damage,count = 0,0,0
        for i in range(3):
            path = folder/method/f"partif-{i+1:04d}.png"
            if not path.exists(): continue
            count += 1
            source = Image.open(folder/f"{i+1}.png").convert("RGB")
            image = Image.open(path)
            assert image.size == source.size and not image.info and image.mode=="RGB"
            for rect,secret in truth[group,i]:
                if secret:
                    ink = source.crop(rect).convert("L").point(
                        lambda v:255 if (v>140 if layout=="inverted" else v<140) else 0)
                    assert ink.getbbox()
                    leaks += bool(ImageChops.multiply(ink,image.crop(rect).convert("L")).getbbox())
                else:
                    damage += bool(ImageChops.difference(source.crop(rect),image.crop(rect)).getbbox())
        if method.endswith("-guided") and count:
            assert count == 3
            strip = Image.open(folder/method.replace("guided","strip")/"partif-0001.png")
            y = 0
            for i in range(3):
                single = Image.open(folder/method/f"partif-{i+1:04d}.png")
                x = (strip.width-single.width)//2
                assert strip.crop((x,y,x+single.width,y+single.height)).tobytes() == single.tobytes()
                y += single.height+16
            assert y-16 == strip.height and not strip.info
        ok = variant in ("valid","mobile","internal","unmarked") and count==3 and not leaks and not damage
        results.append(dict(group=group,layout=layout,variant=variant,method=method,
                            count=count,leaks=leaks,damage=damage,usable=ok))
(root/"challenge.json").write_text(json.dumps(results,indent=1))
for method in methods:
    rows = [r for r in results if r["method"]==method]
    print(method, "full, usable, exposed, damaged",*(sum(p(r) for r in rows) for p in
          (lambda r:r["count"]==3,lambda r:r["usable"],lambda r:r["leaks"]>0,lambda r:r["damage"]>0)))
    for v in variants:
        subset = [r for r in rows if r["variant"]==v]
        print(v,sum(r["count"]==3 for r in subset),sum(r["usable"] for r in subset))
print("PASS exact pixels on every generated strip. Eligibility still depends on human review.")

checked = 0
for group,(layout,variant) in labels.items():
    if variant != "order": continue
    folder = base/group
    strip = Image.open(folder/"ordered-strip"/"partif-0001.png")
    y = 0
    for k,source in enumerate([1,3,2],1):
        current = folder/"ordered"/f"partif-{k:04d}.png"
        assert current.read_bytes() == (folder/"standard"/f"partif-{source:04d}.png").read_bytes()
        page = Image.open(current)
        x = (strip.width-page.width)//2
        assert strip.crop((x,y,x+page.width,y+page.height)).tobytes() == page.tobytes()
        y += page.height+16
    assert y-16 == strip.height
    checked += 1
assert checked == 6
print("PASS six supplied permutations, file order and unscaled strip pixels")
