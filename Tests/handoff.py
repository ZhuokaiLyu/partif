"""Synthetic check only. The screen driver simulates human decisions."""
from pathlib import Path
import json, subprocess, sys, hashlib
from PIL import Image, ImageFont, ImageDraw, ImageChops

root = Path(sys.argv[1])
cases = root / "cases"
cases.mkdir()
font = ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", 34)
scenes = ["normal", "shift", "reorder", "missing", "repeat", "noField", "other",
          "context", "phone", "hidden", "badtime", "twoCodes", "unknown"]
roles = ["版本 6.2.1", "时间 14:32", "错误码 E407"]
steps = ["操作前  同步设置", "操作中  同步进度 70%", "报错后  网络连接异常"]
tags = ["manual","fixed","plain","all","each","guided"]
marks = {}
originals = {}
for scene in scenes:
    here = cases / scene
    here.mkdir()
    order = {"missing":[0, 2], "reorder":[1, 0, 2], "repeat":[0, 0, 2]}.get(scene, [0, 1, 2])
    for i, role in enumerate(order):
        im = Image.new("RGB",(1200,680),"white")
        pen = ImageDraw.Draw(im)
        public, private = [], []
        code = "Q25" if scene == "other" and role == 1 else "Q24"
        step = "" if scene == "context" and role == 2 else steps[role]
        field = roles[role]
        if scene == "noField" and role == 1: field = "进度 70%"
        if scene == "badtime" and role == 1: field = "时间 28:68"
        if scene == "unknown" and role == 2: field = "错误码 未知"
        rows = [(step+"    /    "+code,False),(field,False),("邮箱 help@example.org",True)]
        if scene == "shift" and role != 0: rows[1], rows[2] = rows[2], rows[1]
        if scene == "twoCodes" and role == 2: rows.append(("错误码 E408",False))
        if scene == "phone" and role == 1: rows.append(("电话 13800001234",True))
        if scene == "hidden" and role == 2: rows.append(("内部代号 青屿",True))
        for j,(value,secret) in enumerate(rows):
            xy = (68, 38 + 148*j)
            pen.text(xy,value,font=font,fill="#16262b")
            box = pen.textbbox(xy,value,font=font)
            (private if secret else public).append(box)
        path = here / f"{i+1}.png"
        im.save(path)
        originals[path] = hashlib.sha256(path.read_bytes()).digest()
        marks[scene,i] = (public,private)
        if i == 0: template = private[:1]
        for tag in ["manual","fixed"]:
            out = im.copy()
            for x,y,r,b in (private if tag == "manual" else template):
                ImageDraw.Draw(out).rectangle((x-7,y-7,r+7,b+7),fill="black")
            (here/tag).mkdir(exist_ok=True)
            out.save(here/tag/f"partif-{i+1:04d}.png")
# An unresolved label must not discard later, definite repair positions.
sample = Image.new("RGB",(1150,710),"white")
pen = ImageDraw.Draw(sample)
for j,line in enumerate(["导出资料", "密码：", "demo@example.org", "13900004567", "当前进度  75%"]):
    pen.text((68,43+128*j),line,font=font,fill="#173358")
sample.save(root/"uncertain.png")
subprocess.run([root/"handoff",root],check=True,timeout=1000)
assert all(hashlib.sha256(p.read_bytes()).digest() == h for p,h in originals.items())
data = {}
fail = []
for scene in scenes:
    here = cases / scene
    data[scene] = {}
    for tag in tags:
        row = dict(written=0, exposed=0, damaged=0)
        for i in range(3):
            path = here/tag/f"partif-{i+1:04d}.png"
            if not path.exists(): continue
            row["written"] += 1
            source = Image.open(here/f"{i+1}.png").convert("RGB")
            raw = Image.open(path)
            assert raw.size == source.size and raw.convert("RGBA").getchannel("A").getextrema() == (255,255)
            img = raw.convert("RGB")
            if tag == "guided":
                assert path.read_bytes() == (here/"plain"/path.name).read_bytes()
            public,private = marks[scene,i]
            for box in private:
                # Only score ink pixels; neither white paper nor unchanged letters count as black.
                src = source.crop(box).convert("L")
                ink = src.point(lambda v: 255 if v < 150 else 0)
                assert ink.getbbox()
                row["exposed"] += int(ImageChops.multiply(img.crop(box).convert("L"),ink).getbbox() is not None)
            for box in public:
                row["damaged"] += int(ImageChops.difference(img.crop(box),source.crop(box)).getbbox() is not None)
        # The receiver needs three ordered, valid roles for one incident with context.
        complete = scene in ("normal","shift","phone","hidden")
        row["usable"] = complete and row["written"] == 3 and not row["exposed"] and not row["damaged"]
        data[scene][tag] = row
    guided = data[scene]["guided"]
    if scene in ("normal","shift") and not guided["usable"]: fail.append(scene)
    if scene in ("missing","reorder","repeat","noField","badtime","twoCodes","unknown","phone","hidden","context") and guided["written"]: fail.append(scene)
    if guided["written"]:
        strip = Image.open(here/"strip"/"partif-0001.png")
        assert strip.size == (1200,680*3+32) and strip.mode=="RGB" and not strip.info
        for i in range(3):
            expected = Image.open(here/"plain"/f"partif-{i+1:04d}.png")
            assert strip.crop((0,i*696,1200,i*696+680)).tobytes() == expected.tobytes()
    print(scene,*(f"{t}={r['written']}/{r['exposed']}/{r['damaged']}" for t,r in data[scene].items()))
(root/"measure.json").write_text(json.dumps(data,indent=2))
for t in tags:
    print(t,"eligible",sum(row[t]["usable"] for row in data.values()),"full",sum(row[t]["written"]==3 for row in data.values()))
if fail: raise AssertionError(fail)
print("PASS all predeclared structural cases. Customer identity, meaning and unlabelled content still need human review.")
