"""Synthetic long screenshot comparison. Run: python3 Tests/longshot.py CLI NEW_DIR [holdout|seams] [--check]."""
import json, subprocess, sys, time
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import numpy as np
from reportlab.graphics.barcode.qr import QrCodeWidget

# name, width, height, type, text size, target centers (from top in px), theme
CASES = [
    ("control",720,1440,"邮箱",26,[96,728,1370],"light"),
    ("chat",720,5400,"邮箱",26,[100,1440,2875,5300],"light"),
    ("dark",780,8320,"邮箱",24,[88,1540,4050,6380,8250],"dark"),
    ("mini",640,11520,"邮箱",19,[132,1536,4615,6160,11434],"light"),
    ("mixed",1080,15840,"邮箱",30,[96,2048,4670,8012,12400,15700],"mixed"),
    ("calls",828,9636,"电话",27,[105,1855,3622,4920,7910,9560],"light"),
    ("night",736,12600,"电话",24,[89,1292,3815,7675,12520],"dark"),
    ("quoted",720,7040,"姓名",25,[91,1522,4097,6950],"gray"),
    ("login",864,10080,"账号",26,[115,1710,5200,8600,10000],"light"),
    ("joined",720,7480,"电话",24,[165,1510,3046,4582,7330],"wrap"),
    ("split",1060,8740,"邮箱",27,[96,1521,4030,8640],"split"),
    ("tight",720,6460,"邮箱",23,[135,1344,2908,4966,6370],"dense"),
    ("codes",840,8700,"二维码",26,[240,1420,3080,6124,8490],"qr"),
    ("negative",750,6660,"邮箱",23,[],"light"),
    ("absent",804,5030,"邮箱和电话",28,[144,4030],"light"),
    ("adjacent",820,6020,"电话",25,[920,2600,5800],"orders"),
    ("twins",750,9040,"邮箱",25,[80,1430,1522,2970,3060,8880],"light"),
    ("longest",576,21600,"电话",21,[81,1620,7681,13105,19400,21530],"light"),
]
HOLDOUT = [
    ("gray2",690,13471,"邮箱",21,[138,2002,3889,7381,11279,13383],"gray"),
    ("night2",934,12012,"姓名",29,[133,1745,5763,9720,11910],"dark"),
    ("calls2",659,16430,"电话",20,[103,2501,4918,10207,16350],"mixed"),
    ("split2",1125,7229,"邮箱",28,[80,2890,5249,7148],"split"),
    ("codes2",900,10698,"二维码",28,[237,2330,4780,7640,10493],"qr"),
    ("blank2",650,7300,"电话",22,[],"orders"),
]
# Additional diagnostic inputs after freezing main and holdout sets.
SEAMS = [
    ("exact",720,5632,"邮箱",23,[1408,2816,4224],"light"),
    ("bridge",720,5632,"电话",24,[1378,2786,4194],"wrap"),
    ("qrSeams",720,5632,"二维码",24,[1408,2816,4224],"qr"),
    ("lossy",720,5632,"邮箱",23,[89,1408,2816,4224,5550],"lossy"),
    ("lower",720,5632,"邮箱",23,[160,1408,2816,4224,5500],"lower"),
    ("controlOrders",720,5632,"电话",24,[],"negativeOrders"),
]
def create(case, path):
    key,w,h,target,size,centers,style=case
    dark = style=="dark"
    bg,fg = ("#202933","#edf2f5") if dark else ("#ffffff","#182533")
    img=Image.new("RGB",(w,h),bg)
    d=ImageDraw.Draw(img)
    hidden, visible = [], []
    def put(x,cy,s,n,secret=False,ink=fg):
        font=ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc", n)
        y=cy-n//2
        box=d.textbbox((x,y),s,font=font)
        assert 0 <= box[0] < box[2] < w and 0 <= box[1] < box[3] < h
        d.text((x,y),s,fill=ink,font=font)
        (hidden if secret else visible).append(box)
    for i,y in enumerate(centers):
        n=size if style!="mixed" else ([48,18,24][i%3])
        x=round(w*0.08)
        if style=="qr":
            qr=QrCodeWidget("https://example.org/demo"+str(i))
            qr.qr.make()
            m=qr.qr.modules
            a=6
            side=len(m)*a
            left=w//2-side//2
            top=y-side//2
            for j,row in enumerate(m):
                for k,v in enumerate(row):
                    if v:
                        xx,yy=left+k*a,top+j*a
                        d.rectangle((xx,yy,xx+a-1,yy+a-1),fill="#151515")
            hidden.append((left,top,left+side,top+side))
            continue
        if style=="split":
            put(x,y,"错误码 E407",n)
            x=w//2
        if style=="orders":put(x,y+82,"订单号 02026012121",n)
        if style=="lower":put(x,y+43,"本周处理进度",n)
        if style=="dense":put(x,y-43,"本周处理进度",n)
        if style=="wrap":
            put(x,y,"电话 138 00",n,True)
            put(x,y+60,"00 0001",n,True)
            continue
        text={"电话":"电话 13800000001","姓名":"姓名 林小舟","账号":"账号 team_007"}.get(target,"邮箱 demo@example.org")
        ink="#96999c" if style=="gray" else fg
        put(x,y,text,n,True,ink)
    for k,y in enumerate(range(180,h-80,258)):
        if any(abs(y-z)<(176 if style=="qr" else 142) for z in centers): continue
        n=min(size,25)
        x=40 if k%3 else w-325
        d.rounded_rectangle((x-12,y-31,x+282,y+34),14,fill="#2d3e4a" if dark else "#eef3f7")
        put(x,y,"项目进度  周四确认",n)
    if not centers:put(48,80,"记录编号 20261220",size)
    if style=="negativeOrders":
        for y in [90,1408,2816,4224]:
            put(48,y,"订单号 02026012121",size)
    if style=="lossy":
        # Decode once to isolate OCR quality from different JPEG decoders.
        from io import BytesIO
        buf=BytesIO()
        img.save(buf, format="JPEG", quality=50)
        img=Image.open(buf).convert("RGB")
    img.save(path)
    return hidden,visible

def compare(cli,root,cases):
    root.mkdir()
    rows=[]
    for case in cases:
        key,w,h,target,size,centers,style=case
        path=root/(key+".png")
        hidden,visible=create(case,path)
        dest = root/key
        sentence="遮住"+target+("，保留错误码" if style=="split" else "")
        req=dict(instruction=sentence, inputs=[str(path)],output=str(dest))
        start=time.monotonic()
        p=subprocess.run([str(cli)],input=json.dumps(req).encode(),capture_output=True,timeout=240)
        elapsed=round(time.monotonic()-start,2)
        assert p.returncode in (0,2), (key,p.stdout,p.stderr[:150])
        result=json.loads(p.stdout)["results"][0]
        item=dict(key=key,task=sentence,shape=[w,h],style=style,hidden=hidden,visible=visible,
                  seconds=elapsed,state=result["state"],regions=result["regions"],bad=[],over=[])
        if result["state"]=="saved_for_review":
            with Image.open(dest/result["file"]) as out, Image.open(path) as source:
                assert out.size==source.size
                for j,area in enumerate(hidden):
                    if np.asarray(out.crop(area).convert("RGB")).max()!=0:item["bad"].append(j)
                for j,area in enumerate(visible):
                    if source.crop(area).convert("RGB").tobytes()!=out.crop(area).convert("RGB").tobytes():
                        item["over"].append(j)
            item["grade"]="both" if item["bad"] and item["over"] else "miss" if item["bad"] else "over" if item["over"] else "ok"
        else:
            item["grade"]="blocked"
            assert not list(dest.glob("*.png"))
        rows.append(item)
        print(key,item["state"],item["grade"],result["regions"],len(hidden),item["bad"],item["over"],elapsed,flush=True)
        (root/"metrics.json").write_text(json.dumps(rows,ensure_ascii=False,indent=1))
    return rows

if __name__=="__main__":
    cases = HOLDOUT if "holdout" in sys.argv[3:] else SEAMS if "seams" in sys.argv[3:] else CASES
    rows = compare(Path(sys.argv[1]).resolve(strict=True),Path(sys.argv[2]).resolve(), cases)
    if "--check" in sys.argv[3:]:
        stopped = dict(negative="empty_page", absent="missing_target", tight="adjacent_row",
                       blank2="empty_page", lower="adjacent_row", controlOrders="empty_page")
        for r in rows:
            assert r["state"] == stopped.get(r["key"], "saved_for_review"), r["key"]
            assert not r["bad"] and not r["over"], r["key"]
            if r["key"] in ("exact","qrSeams","bridge"):
                assert r["regions"] == len(r["hidden"]), r["key"]
