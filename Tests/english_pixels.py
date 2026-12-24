from PIL import Image, ImageDraw, ImageFont, ImageChops
from pathlib import Path
import json,subprocess,tempfile,sys
with tempfile.TemporaryDirectory() as d:
 root=Path(d)
 f=root/'source.png'
 im=Image.new('RGB',(1250,530),'white')
 draw=ImageDraw.Draw(im)
 font=ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial.ttf',35)
 for y, t in [(44,'Sync failed'),(154,'Error code: E407'),(274,'Email: support.user@example.test'),(394,'/opt/partif-demo/logs/partif-demo.log')]:
  draw.text((55,y),t,fill='black',font=font)
 im.save(f)
 orig=f.read_bytes()
 req=dict(inputs=[str(f)],instruction="Hide email addresses and file paths, keep error codes.",output=str(root/'drafts'))
 result=subprocess.run([sys.argv[1]],input=json.dumps(req).encode(),capture_output=True)
 receipt=json.loads(result.stdout)
 print(receipt)
 assert result.returncode==0 and receipt['saved']==1 and receipt['results'][0]['regions']==2
 assert f.read_bytes()==orig
 after=Image.open(next((root/'drafts').glob('*.png'))).convert('RGB')
 assert after.size==im.size
 assert not ImageChops.difference(im,after).crop((0,0,1250,225)).getbbox()
 for y in [274,394]:
  rect=(0,y-5,1250,y+70)
  bounds=ImageChops.invert(im.crop(rect)).getbbox()
  assert bounds and not after.crop(rect).crop(bounds).getbbox()
 print('PASS English saved image: source unchanged, error code and header identical, email and path fully opaque black')
