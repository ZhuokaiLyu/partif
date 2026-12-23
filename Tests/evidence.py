"""Synthetic pairs and independent PNG parser. No application code imported."""
import sys, struct, zlib
from pathlib import Path
import numpy as np
from PIL import Image, PngImagePlugin
assert __debug__
q = Path(sys.argv[1])
regions = dict(support=[(40,104,300,180)],flow=[(80,194,610,260),(436,324,950,386)],
               edge=[(0,0,1,1),(6,7,24,22),(18,15,28,26),(63,35,64,36)],long=[(1,3960,32,4000)])
if sys.argv[2]=='prepare':
    rng=np.random.default_rng(407)
    src=rng.integers(0,256,(36,64,4),dtype=np.uint8)
    src[:,:,3]=255
    src[10,10,3]=0
    src[12,12]=[0,0,0,128]
    alt=255-src
    for x,y,X,Y in regions['edge']: alt[y:Y,x:X]=src[y:Y,x:X]
    alt[10,10,:3]=255-src[10,10,:3]
    for key,pixels,level in [('A',src,0),('B',alt,9)]:
        meta=PngImagePlugin.PngInfo()
        meta.add_text('Comment','PRIVATE_MARKER_'+key)
        meta.add_itxt('OCR','fictional hidden '+key)
        Image.fromarray(pixels).save(q/f'private-{key}.png',pnginfo=meta,compress_level=level)
    Image.new('RGB',(32,4000),'#174331').save(q/'long.png')
    Image.new('RGB',(4097,1)).save(q/'oversize.png')
    Image.new('P',(4,4)).save(q/'indexed.png')
    Image.new('RGB',(4,4)).save(q/'jpg.png',format='JPEG')
    Image.new('RGB',(4,4)).save(q/'animated.png',save_all=True,append_images=[Image.new('RGB',(4,4),'white')])
    (q/'link.png').symlink_to(q/'private-A.png')
    data=(q/'private-A.png').read_bytes()
    (q/'short.png').write_bytes(data[:-8])
    (q/'trailer.png').write_bytes(data+b'junk')
    (q/'bad-crc.png').write_bytes(data[:-1]+bytes([data[-1]^1]))
    sys.exit()

def read(p):
    b=p.read_bytes()
    assert b[:8]==b'\x89PNG\r\n\x1a\n' and b'PRIVATE_MARKER' not in b
    i=8
    for tag in (b'IHDR',b'IDAT',b'IEND'):
        n=int.from_bytes(b[i:i+4],'big')
        assert b[i+4:i+8]==tag
        payload=b[i+8:i+8+n]
        assert zlib.crc32(tag+payload)==int.from_bytes(b[i+8+n:i+12+n],'big')
        if tag==b'IHDR':
            w,h,d,c,a,f,t=struct.unpack('>IIBBBBB',payload)
            assert (d,c,a,f,t)==(8,2,0,0,0)
        elif tag==b'IDAT':
            z=zlib.decompressobj()
            raw=z.decompress(payload)
            assert z.eof and not z.unused_data and len(raw)==(3*w+1)*h
            assert not any(raw[::3*w+1])
        else: assert not n
        i+=n+12
    assert i==len(b)
    arr=np.array(Image.open(p))
    assert arr.shape==(h,w,3) and arr.tobytes()==np.frombuffer(raw,'u1').reshape(h,-1)[:,1:].tobytes()
    return arr

for name,boxes in regions.items():
    source=read(q/f'{name}-before.png')
    if name=='edge':
        im=Image.open(q/'private-A.png')
        assert np.array_equal(source,np.array(Image.alpha_composite(Image.new('RGBA',im.size,'white'),im).convert('RGB')))
    for style in ['card','plain','capsule','ink']:
        result=read(q/f'{name}-{style}.png')
        ink=style=='ink'
        if ink: assert source.shape==result.shape
        pos=24 if style=='card' else 88
        outside=np.ones(result.shape[:2],bool)
        for x,y,X,Y in boxes:
            dx,dy=(x,y) if ink else (24 if style=='card' else 40,pos)
            s=np.s_[dy:dy+Y-y,dx:dx+X-x]
            assert np.array_equal(source[y:Y,x:X],result[s]),(name,style)
            outside[s]=False
            pos+=Y-y+(20 if style=='card' else 44)
        if style=='card':
            expected=np.full_like(result,255)
            y0=24
            for x,y,X,Y in boxes:
                expected[y0:y0+12,8:12]=[19,97,79]
                y0+=Y-y+20
            assert np.array_equal(result[outside],expected[outside])
        if ink: assert len(np.unique(result[outside].reshape(-1,3),axis=0))<=5
    assert (q/f'{name}-capsule.png').read_bytes()!=(q/f'{name}-plain.png').read_bytes()
for note in ('list.txt','chat-list.txt'):
    t=(q/note).read_text()
    assert not any(v in t for v in ('/', '@', 'PRIVATE', 'DEMO','林小树','E407','private-', 'example', '.png'))
print('PASS independent PNG structure, zlib bounds, RGB, alpha, 16 outputs / 32 selected rectangles, two clipboard/list texts')
