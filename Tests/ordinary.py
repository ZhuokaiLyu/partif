"""Synthetic ordinary documents only. Check saved copies and review stops from a local CLI."""
import itertools,tempfile,json,subprocess,io,sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops
def build(args,src,challenge=None):
    theme,dark,n,face,long,person,quality=args
    h=3920 if long else 1830
    bg,fg,light=('#24272f','#f8f8f7','#adb7c4') if dark else ('#f9fafb','#1f252a','#747d88')
    im=Image.new('RGB',(828,h),bg)
    d=ImageDraw.Draw(im);public=[];private=[]
    def put(text,x,y,dest,size,color):
        font=ImageFont.truetype('/System/Library/Fonts/'+['Hiragino Sans GB.ttc','STHeiti Light.ttc'][face],size)
        b=d.textbbox((x,y),text,font=font)
        assert b[0]>0 and b[2]<im.width and b[3]<im.height
        d.text((x,y),text,font=font,fill=color)
        dest.append(b)
    put('姓名 '+['沈青砚','焦湛'][person],47,42,private,30,fg)
    title,groups=[
      ('设备记录 / 测试工单',[('错误码 1082','等待连接'),('浏览器版本 17.3','准备重启'),('已保存截图','等待复核'),('网络状态正常','故障复现')]),
      ('物资核对 / 样例清单',[('不锈钢杯','两箱已收'),('封口纸袋','尚未寄出'),('除尘棉布','部分到货'),('牛皮纸箱','送至仓库')]),
      ('出行计划 / 虚构行程',[('周一上午','办理入住'),('周二午后','参观展馆'),('周三上午','前往车站'),('周四傍晚','返回住处')])][theme]
    put(title,48,149,public,29,fg)
    if challenge:
        groups = [('测试环境','正在安装'),('读写测试','正在运行'),('数据同步','等待上传'),('版本核验','已经完成')]
    for i,y in enumerate(range(270,h-142,187 if not challenge else 167)):
        main,body=groups[i%4]
        number = i+1
        if challenge == 'gap' and i >= 8:
            number += 1
        if challenge == 'repeat' and i == 10:
            number -= 1
        if challenge == 'hidden' and i == 8:
            main = "回复 @沈青砚：收到"
        if challenge == 'extra' and i == 8:
            put("@沈青砚",62,y+90,public,n,light)
        if challenge == 'nickname' and i % 4 == 0:
            body = '月亮小舟'
        if challenge == 'single' and i == 8:
            body = '榆林'
        if challenge == 'mention' and i == 8:
            body = '@沈青砚'
        put(main,62,y,public,n,fg)
        put(body,62,y+int(1.9*n),public,n,light)
        put('第 '+str(number)+(' 条' if challenge else ' 项'),605 if challenge else 565,y,public,21,fg)
    buf=io.BytesIO();im.save(buf,'JPEG',quality=quality)
    orig=Image.open(buf).convert('RGB');orig.save(src,compress_level=1)
    return orig,private[0],public
def test(exe,src,out,original,secret,public,instruction='遮住姓名'):
    req=dict(inputs=[str(src)],output=str(out),instruction=instruction)
    response=subprocess.run([exe],input=json.dumps(req).encode(),capture_output=True,timeout=240)
    result=json.loads(response.stdout)['results'][0]
    files=list(out.glob('*.png'))
    saved=result['state']=='saved_for_review'
    assert len(files)==int(saved)
    row=dict(state=result['state'],complete=None,touched=None)
    if saved:
        copy=Image.open(files[0]).convert('RGB')
        assert copy.size==original.size
        row.update(complete=max(t[1] for t in copy.crop(secret).getextrema())==0,
            touched=sum(ImageChops.difference(original.crop(b),copy.crop(b)).getbbox() is not None for b in public))
    return row

def cases(challenge):
    if challenge:
        for variant in ['clean','gap','repeat','extra','single','mention','hidden','nickname','quote']:
            for dark, n, face, quality in itertools.product(range(2),[14,20],range(2),[38,89]):
                yield (0,dark,n,face,1,0,quality), variant
    else:
        for args in itertools.product(range(3),range(2),[14,20,26],range(2),range(2),range(2),[32,82]):
            yield args, None


if __name__ == '__main__':
    with open(sys.argv[2],'x') as f:
        for i,(args,variant) in enumerate(cases('--challenge' in sys.argv)):
            with tempfile.TemporaryDirectory() as td:
                p=Path(td)
                src=p/'test.png'
                orig,secret,public=build(args,src,variant)
                row=dict(zip(('layout','dark','n','font','long','person','q'),args),index=i,
                         public=len(public),variant=variant)
                instruction = '遮住姓名和引用昵称' if variant=='quote' else '遮住姓名'
                row["result"]=test(sys.argv[1],src,p/"out",orig,secret,public,instruction)
                print(json.dumps(row),file=f,flush=True)
