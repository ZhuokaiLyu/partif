"""Adversarial public and private cards. No original chat data or remote calls."""
import io, itertools, json, random, sys, tempfile, subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops


def render(args,path):
    kind,n,theme,quality,seed = args
    rng = random.Random(seed+721)
    bg,fg,panel,muted,chat = (
        ('#242729','#ffffff','#343638','#b5b5b5','#494752') if theme else
        ('#ededed','#131313','#dedede','#676767','#ffffff')
    )
    im=Image.new('RGB',(864,5390),bg)
    d=ImageDraw.Draw(im)
    face='/System/Library/Fonts/'+['STHeiti Light.ttc','Hiragino Sans GB.ttc'][seed]
    hidden=[];public=[];labels=[];names=[]
    def add(x,y,s,target,size=n,color=muted):
        f=ImageFont.truetype(face,size)
        b=d.textbbox((x,y),s,font=f)
        assert b[2]<im.width and b[3]<im.height
        d.text((x,y),s,font=f,fill=color)
        target.append(b)
        return b[2]
    anchor=(34,46,94,106)
    for j in range(19):
        y=46+j*274
        x=rng.choice([117,117,250]) if j else 117
        d.rounded_rectangle((34,y,93,y+59),12,'#69224d')
        d.rounded_rectangle((x,y,x+478,y+57),9,chat)
        add(x+15,y+11,rng.choice(['晚点沟通','发你参考','麻烦了','确认一下']),public,25,fg)
        y+=rng.randint(72,102)
        if kind!='plain':
            d.rounded_rectangle((x,y,x+450,y+2*n+40),9,panel)
        a=x+16
        b=y+7
        if kind=='public' or (kind=='hybrid' and j%3==0):
            # Same card geometry, but only public status messages, no authors.
            end=add(a,b,rng.choice(['订单状态','更新记录','会议通知','提醒事项','使用说明']),labels)
            if j%2:
                add(end+19,b,'查看详情',public)
            else:
                add(a,b+n+12,'请及时查收',public)
        else:
            author=['章瑾','宋小诗','柚子_27','Luka.K','小井-A','487530'][j%6]
            prefix=[author+'：','回复 '+author+'：','「'+author+'」','@'+author][j%4]
            end=add(a,b,prefix,hidden)
            # The stricter metric includes punctuation. Also count only
            # the author cells, excluding the opening and closing markers.
            f=ImageFont.truetype(face,n)
            before=prefix[:prefix.index(author)]
            x0=a+round(d.textlength(before,font=f))
            names.append(d.textbbox((x0,b),author,font=f))
            gap=0 if kind=='joined' else rng.choice([3,7,16])
            add(end+gap,b,rng.choice(['等我一下','大概五点','带齐资料','核对后发']),public)
            if kind=='wrapped':
                add(a,b+n+10,'这里还有第二行正文',public)
    buf=io.BytesIO()
    im.save(buf,'JPEG',quality=quality)
    orig=Image.open(buf).convert('RGB')
    orig.save(path,compress_level=1)
    return orig,anchor,hidden,public,labels,names


def check(args,root,exe):
    src=root/'in.png';dst=root/'out.png'
    orig,anchor,hidden,public,labels,names=render(args,src)
    meta=json.loads(subprocess.check_output([exe,src,','.join(map(str,anchor)),
                    '遮住引用昵称',dst,'--tight'],timeout=180))
    assert meta['stop']
    with Image.open(dst) as png:
        out=png.convert('RGB')
    dst.unlink()
    assert orig.size==out.size
    def changed(box):
        return ImageChops.difference(orig.crop(box),out.crop(box)).getbbox() is not None
    def missed(box):
        return max(c[1] for c in out.crop(box).getextrema())!=0
    return dict(args=args,authors=len(hidden),miss=sum(map(missed,hidden)),name_miss=sum(map(missed,names)),
                public=len(public),damage=sum(map(changed,public)),labels=len(labels),false=sum(map(changed,labels)))


if __name__=='__main__':
    with tempfile.TemporaryDirectory() as td, open(sys.argv[2],'x') as log:
        for args in itertools.product(['public','hybrid','joined','wrapped','plain'],[14,22,28],range(2),[26,73],range(2)):
            print(json.dumps(check(args,Path(td),sys.argv[1])),file=log,flush=True)
