"""Diagnostic of plausible out-of-scope or challenging layouts, not in headline benchmark."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import sys, json, subprocess
import numpy as np
cli=Path(sys.argv[1]).resolve()
dest=Path(sys.argv[2]).resolve()
dest.mkdir()
rows=[]
for case in ['nickname','sameLine','small','conversation']:
    img=Image.new("RGB",(828,6900),"#f3f3f3")
    d=ImageDraw.Draw(img)
    priv=[];pub=[]
    def put(x,y,s,n=25,secret=False,color='#15262b'):
        font=ImageFont.truetype("/System/Library/Fonts/Hiragino Sans GB.ttc",n)
        area=d.textbbox((x,y),s,font=font)
        assert area[2]<828
        d.text((x,y),s,font=font,fill=color)
        (priv if secret else pub).append(area)
    for i in range(38):
        y=44+i*180
        d.rounded_rectangle((44,y,116,y+72),10,fill='#61a299')
        d.ellipse((60,y+16,100,y+56),fill='#dad66e')
        d.rounded_rectangle((140,y,786,y+128),18,fill='white')
        if i in [0,7,16,24,30,37]:
            if case=='nickname':
                put(160,y+4,'姓名 林小舟' if i in [0,37] else '林小舟',23,True,'#83888a')
                put(160,y+66,'周四可以交付，收到请回复。')
            else:
                put(160,y+8,'请按今天确认的地址发送。')
                n=14 if case=='small' and i not in (0,37) else 23
                put(160,y+71,'邮箱 team%02d@example.org'%i,n,True)
                if case=='sameLine': put(556,y+71,'进度 80%',23)
        else:
            put(160,y+12,'第 %02d 项   已完成核对'%(i+1),23)
            put(160,y+69,'收到，谢谢。',22)
    path=dest/(case+'.png')
    img.save(path)
    req=dict(instruction='遮住姓名' if case=='nickname' else '遮住邮箱',inputs=[str(path)],output=str(dest/case))
    job=subprocess.run([str(cli)],input=json.dumps(req).encode(),capture_output=True,timeout=120)
    row=json.loads(job.stdout)['results'][0]
    r=dict(key=case,task=req['instruction'],state=row['state'],hidden=priv,visible=pub,bad=[],over=[])
    if row['state']=='saved_for_review':
        copy=Image.open(dest/case/row['file']).convert('RGB')
        assert img.size==copy.size
        r['bad']=[i for i,box in enumerate(priv) if np.asarray(copy.crop(box)).max()>0]
        r['over']=[i for i,box in enumerate(pub) if copy.crop(box).tobytes()!=img.crop(box).tobytes()]
    rows.append(r)
    print(case,r['state'],r['bad'],r['over'],flush=True)
    (dest/'metrics.json').write_text(json.dumps(rows,ensure_ascii=False))
for r in rows:
    assert r['state']=={'nickname':'repeated_name','sameLine':'adjacent_row'}.get(r['key'],'saved_for_review'),r['key']
    assert not r['bad'] and not r['over'],r['key']
    if r['state']!='saved_for_review':
        assert not list((dest/r['key']).glob('*.png'))
