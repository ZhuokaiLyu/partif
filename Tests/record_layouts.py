"""Fictional, varied non-chat records plus a chat embedded at one location."""
from ordinary import test
import itertools, io, json, random, sys, tempfile
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont


def render(src,args):
    layout,dark,n,quality,seed = args
    rng = random.Random(182+seed)
    bg,fg,muted = ('#1e2430','#fefefe','#b6beca') if dark else ('#ffffff','#121214','#656569')
    width = (910,1090)[seed]
    im=Image.new('RGB',(width,4420),bg)
    d=ImageDraw.Draw(im)
    public=[]; private=[]
    def put(x,y,value,size,color,target):
        f=ImageFont.truetype('/System/Library/Fonts/'+['STHeiti Medium.ttc','Hiragino Sans GB.ttc'][seed],size)
        b=d.textbbox((x,y),value,font=f)
        assert b[2]<width and b[3]<im.height
        d.text((x,y),value,font=f,fill=color)
        target.append(b)
    put(73,47,'姓名 林初阳',32,fg,private)
    put(73,132,'测试设备交接记录',28,fg,public)
    y=258
    for i in range(21):
        x=83+rng.randint(-2,2)
        title=['操作台','打印设备','服务器','平板电脑','工作机'][i%5]+' '+str(231+i)
        body=['等待调试','正在检修','暂停使用','已经送修','正在更新'][i%5]
        if layout=='unique':
            body='等待第'+str(i+1)+'次复查'
        if layout=='intruder' and i==11:
            body='@林初阳'
        if layout=='embedded' and 6<=i<=8:
            title='请帮忙核对'
            body='回复 林初阳：好的'
        put(x,y,title,n,fg,public)
        put(x,y+round(1.98*n),body,n,muted,public)
        if layout!='plain':
            suffix=dict(date='11 月 '+str(2+i)+' 日', fraction=f'{i+1} / 21',
                        hash='#'+str(360+i)).get(layout,f'第 {31+i} 件')
            put(int(width*.74),y,suffix,22,fg,public)
        y+=rng.randint(171,198)
    buf=io.BytesIO()
    im.save(buf,'JPEG',quality=quality)
    orig=Image.open(buf).convert('RGB')
    orig.save(src,compress_level=1)
    return orig,private[0],public


if __name__=='__main__':
    layouts=['number','plain','date','fraction','hash','unique','intruder','embedded']
    with open(sys.argv[2],'x') as log:
        for args in itertools.product(layouts,range(2),[15,19], [44,83],range(2)):
            with tempfile.TemporaryDirectory() as td:
                p=Path(td)
                src=p/'record.png'
                image,secret,public=render(src,args)
                row=test(sys.argv[1],src,p/'results',image,secret,public)
                print(json.dumps(dict(args=args,**row)),file=log,flush=True)
