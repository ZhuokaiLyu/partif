"""python3 Tests/boundary.py /path/to/partif-cli /new/qa-dir"""
import json,subprocess,sys
from pathlib import Path
from PIL import Image,ImageFont,ImageDraw
import numpy as np
cli=Path(sys.argv[1]).resolve(strict=True)
data=Path(sys.argv[2]).resolve()
data.mkdir()
rows={
'row':('姓名',['姓名：林小舟','部门：设计组'],[0]),
'split_name':('姓名',['姓名：','林小舟','部门：设计组'],[1]),
'address_wrap':('地址',['地址：示例市南路','十二号楼 602 室','时间：上午'],[0,1]),
'multiple_name':('姓名',['姓名：林小舟','签收人：陈示例','保留公开备注'],[0,1]),
'sms':('电话',['电话 138 0000 0000','备用 139 0000 0001'],[0,1]),
'international':('电话',['+1 202 555 0143','备用 (202) 555 0186'],[0,1]),
'truncated':('电话',['手机 138 0000 0000','备用电话 139 00','00 0001'],[0,1,2]),
'tele':('电话',['电话：010-5555-0186','受理点：柜台'],[0]),
'mail':('邮箱',['one@example.org','two+list@example.net'],[0,1]),
'grey':('邮箱',['one@example.org','two@example.net'],[0,1]),
'chat_dark':('姓名和电话',['姓名：林小舟','电话：138 0000 0000','取件时间另约'],[0,1]),
'login':('账号和IPv4',['账号：DEMO-NOT-REAL','IP 192.0.2.24','Error 502'],[0,1]),
'redacted':('电话',['EXAMPLE','请明天联系'],[]),
'partial':('电话和邮箱',['电话 138 0000 0000','信息已更新'],[0]),
}
rows.update({
 'extension':('电话',['客服 138 0000 0000','订单号：20260201','952700'],[0]),
 'addr_invoice':('地址',['地址：无名路 18 号','谢谢惠顾'],[0]),
 'sibling':('姓名',['客户姓名：','林小舟','经办人：测试甲'],[1,2]),
 'wrapped_two':('地址',['地址：示例市','楼层：五层','保留到店时间'],[0,1]),
 'short_name':('姓名',['姓名：江一','部门：前台'],[0]),
 'alt_phone':('电话',['电话：138 0000 0000','备用联系 139 00','00 0001'],[0,1,2]),
 'english':('姓名',['Name: Alex Taylor','Attn: Pat Example'],[0,1]),
 'no_space':('电话',['电话：13800000000','备选 13900000001'],[0,1]),
})
def draw(key,lines):
 im=Image.new("RGB",(1056,610),'#222428' if key=='chat_dark' else '#ffffff')
 d=ImageDraw.Draw(im)
 font='/System/Library/Fonts/STHeiti Medium.ttc'
 d.text((62,42),'PARTIF     /     TEST     /     '+key.upper(),fill='#707580',font=ImageFont.truetype(font,27))
 boxes=[]
 for i,line in enumerate(lines):
  p=(64,138+i*126)
  f=ImageFont.truetype(font,22 if key=='grey' and i==1 else 48)
  col='#f0f0f0' if key=='grey' and i==1 else '#ffffff' if key=='chat_dark' else '#18212a'
  d.text(p,line,fill=col,font=f)
  boxes.append(d.textbbox(p,line,font=f))
 im.save(data/(key+'.png'))
 return boxes
boxes={k:draw(k,lines) for k,(_,lines,_) in rows.items()}
def call(tag,cmd,keys):
 path=data/('out-'+tag)
 paths=[data/(k+'.png') for k in keys]
 initial=[p.read_bytes() for p in paths]
 proc=subprocess.run([cli],input=json.dumps(dict(inputs=list(map(str,paths)),instruction='用海蓝像素遮住'+cmd,output=str(path))).encode(),capture_output=True,timeout=180)
 assert initial==[p.read_bytes() for p in paths]
 if not proc.stdout:raise ValueError(proc.stderr[:250])
 reply=json.loads(proc.stdout)
 assert reply.get('requires_review') and proc.returncode in (0,2),reply
 assert len(reply['results']) == len(keys)
 report=[]
 for k,res in zip(keys,reply['results']):
  assert res["state"] == {"redacted":"empty_page","partial":"missing_target"}.get(k,"saved_for_review"), (k,res)
  record=[k,res['state'],res['matches']]
  if 'file' in res:
   assert res["checks"]["verified_pages"] == 1
   a=np.array(Image.open(data/(k+'.png')))
   b=np.array(Image.open(path/res['file']))
   mask=(a!=b).any(axis=2)
   for j in rows[k][2]:
    x,y,w,h=boxes[k][j]
    record.append(round(mask[y:h,x:w].mean().item(),4))
    assert mask[y:h,x:w].all(), (k,j,"target not completely covered")
   if k in ("extension","addr_invoice","row","address_wrap","chat_dark"):
    for j,(x,y,w,h) in enumerate(boxes[k]):
     if j not in rows[k][2]:
      assert not mask[y:h,x:w].any(),(k,j,"public text changed")
  print(record,flush=True)
  report.append(record)
 return report
summary=[]
for n,cmd in enumerate(dict.fromkeys(s[0] for s in rows.values())):
 summary+=call(str(n),cmd,[k for k,v in rows.items() if v[0]==cmd])
(data/'report.json').write_text(json.dumps(summary,ensure_ascii=False,indent=1))

assert len(summary) == 22
print("PASS 20 rendered screenshots and 2 blocked controls")
