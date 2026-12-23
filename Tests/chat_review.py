"""Synthetic targets only. RC11 comparisons use the same generated pages and exact masks.
python3 chat_review.py <ReviewBench> <new-jsonl> [--quick]
"""
import io,itertools,json,random,subprocess,sys,tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops

def render(args):
    layout,width,dark,q,seed=args
    rng=random.Random(71052+seed*11+width)
    colors=('#1e2228','#343c47','#dee6e6','#afbcbf','#272e38') if dark else ('#efefef','#ffffff','#151921','#67696e','#dbdce0')
    bg,bubble,fg,muted,panel=colors
    im=Image.new('RGB',(width,4800),bg)
    d=ImageDraw.Draw(im)
    marks={k:[] for k in ['names','body','titles','metadata','secret','control']}
    def font(pt):
        return ImageFont.truetype('/System/Library/Fonts/'+['STHeiti Light.ttc','Hiragino Sans GB.ttc'][seed%2],pt)
    def put(x,y,s,pt,group=None,ink=muted):
        f=font(pt);b=d.textbbox((x,y),s,font=f)
        assert b[2]<im.width and b[3]<im.height,(b,s)
        d.text((x,y),s,font=f,fill=ink)
        if group:marks[group].append(b)
        return b
    def capture(x,y,pre,who,n,group):
        left=x+round(d.textlength(pre,font=font(n)))
        marks[group].append(d.textbbox((left,y),who,font=font(n)))
    y=58
    names=['雨帆','苏赵阳','阿森73','Li.An','灰猫_X','312906','纪航','周河树','莫笛','沉舟']
    files=['文件名：会议纪要.pdf','附件：运行日志','文件名：使用说明','文件：测试报告.xlsx','附件名称：会议记录','文件名：更新说明.txt','文件名：预算清单','文件名：安装指南']
    metadata=['421 KB · 已下载','1.6 MB · 已接收','72 KB | 下载完成','39 KB  已保存']
    for i in range(16):
        big=round(width*.031)
        n=round(width*rng.uniform(.019,.026))
        x=90 if (i+seed)%4 else width-490
        x+=rng.randrange(-6,6)
        d.rounded_rectangle((x,y,x+rng.randint(270,380),y+big+32),12,bubble)
        put(x+16,y+9,rng.choice(['刚刚发了','明天见。','这个可以','我晚点看','查到了']),big,'body',fg)
        y+=big+rng.randint(45,67)
        title = layout=='files' or (layout in ('blend','hazard') and i%2==0)
        if title or (layout=='blend' and i%3==1):
            d.rounded_rectangle((x,y,x+395,y+2*n+48),9,panel)
        a=x+rng.randint(10,21);b=y+8
        if title:
            j=i if layout=='files' else i//2
            if layout=='hazard':
                pre=['文件名：','附件：','文件：','文件名：'][j%4]
                person=['@叶秋','蒋东川','禾阳39','林音','叶秋','@蒋东川','雨帆','莫笛'][j]
                s=pre+person+['.pdf','的记录','_清单.txt','反馈.xlsx'][j%4]
                put(a,b,s,n)
                capture(a,b,pre,person,n,'secret')
            else:put(a,b,files[(j+seed)%8],n,'titles')
            put(a,b+n+14,metadata[(j+seed)%4],max(14,n-1),'metadata')
        elif layout=='notes':
            put(a,b,['下午两点','资料齐全','来自电脑','详情见下','准备装车','文件同步','今日安排','已完成'][i%8],n,'control')
            put(a,b+n+12,'详情请查收',n,'body')
        else:
            j=i if layout=='bare' else i//2
            who=names[(j+seed)%len(names)]
            kind=(j+seed)%8
            pre=['','回复 ','@','「','','引用 ','',''][kind]
            end=['：','：','','」','','',' -','：'][kind]
            s=pre+who+end
            p=put(a,b,s,n)
            capture(a,b,pre,who,n,'names')
            stacked=kind in (4,5)
            put(a if stacked else p[2]+rng.choice([3,9,14,22]), b+n+10 if stacked else b,
                rng.choice(['晚一点吧','帮忙看看','这条有误','我确认了']),n,'body')
        y+=rng.randint(155,188)
    buf=io.BytesIO();im.save(buf,'JPEG',quality=q)
    orig=Image.open(buf).convert('RGB')
    return orig,marks

def test(exe,args,p):
    orig,marks=render(args)
    src=p/'raw.png';clean=p/'checked.png';bad=p/'leak.png';dst=p/'out.png'
    orig.save(src,compress_level=1)
    expect=[];plans=[]
    for file,keep in [(clean,False),(bad,True)]:
        plan=[];plans.append(plan)
        copy=orig.copy();d=ImageDraw.Draw(copy)
        for key in ('names','secret'):
            for i,(x,y,u,v) in enumerate(marks[key]):
                if keep and (i==args[-1]%len(marks[key])):
                    expect.append((key,(x,y,u,v)));continue
                d.rectangle((x-1,y-1,u,v),fill=0)
                plan.append([x-1,y-1,u+1,v+1])
        copy.save(file,compress_level=1)
    spec=p/'masks.json'
    spec.write_text(json.dumps(plans))
    a=json.loads(subprocess.check_output([exe,src,clean,bad,dst,spec],timeout=180))
    assert a['stop']
    assert dst.exists()==bool(a['boxes'])
    with Image.open(dst if dst.exists() else src) as f:out=f.convert('RGB')
    assert out.size==orig.size
    if dst.exists():dst.unlink()
    result=dict(args=args,boxes=a['boxes'],red=len(a['clean']),bad=len(a['leak']),hints=len(a['hints']))
    for key,boxes in marks.items():
        result[key]=len(boxes)
        if key in ['names','secret']:
            result[key+'_miss']=sum(max(t[1] for t in out.crop(b).getextrema())>0 for b in boxes)
        else:
            result[key+'_damage']=sum(ImageChops.difference(out.crop(b),orig.crop(b)).getbbox() is not None for b in boxes)
    for key,(x,y,u,v) in expect:
        result[key+'_alarm']=int(any(l<=(x+u)/2<=r and t<=(y+v)/2<=b for l,t,r,b in a['leak']))
    return result

if __name__=='__main__':
    with tempfile.TemporaryDirectory() as td,open(sys.argv[2],'x') as log:
        for args in itertools.product(['bare','blend','files','hazard','notes'],[768,964],range(2),[27,68,93],range(2)):
            if '--quick' in sys.argv and (args[1]!=768 or args[3]==93):continue
            print(json.dumps(test(sys.argv[1],args,Path(td))),file=log,flush=True)
