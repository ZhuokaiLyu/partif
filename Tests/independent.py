from pathlib import Path
from PIL import Image
import numpy as np,struct
from pypdf import PdfReader
import sys
d=Path(sys.argv[1])
for name in ('out0.png','only0.png'):
    b=(d/name).read_bytes()
    assert b[:8] == b'\x89PNG\r\n\x1a\n'
    cursor=8; chunks=[]
    while cursor<len(b):
        k=int.from_bytes(b[cursor:cursor+4],'big')
        chunks.append(b[cursor+4:cursor+8]);cursor+=12+k
    assert chunks==[b'IHDR',b'IDAT',b'IEND'] and cursor==len(b)
    im=Image.open(d/name)
    assert im.mode=='RGB' and not im.info
    a=np.asarray(im)
    assert tuple(a[3,3])==(255,0,0) and tuple(a[256,397])==(0,0,255)
    assert np.all(a[72:130,82:240,:]==0)
    if name.startswith('only'):
        assert np.all(a[45:193,:,:]==0) and np.all(a[:45,44:,:]==0) and np.all(a[193:,:290,:]==0)
    else:
        assert np.all(a[50:152,56:268,:]==0)
        assert np.all(a[49,56:268,:]==255) and np.all(a[160,16,:]==255)
    print('PASS Pillow, opaque pixels, PNG chunks and EOF',name)
for name in ('out0.pdf','text.pdf'):
    pdf=PdfReader(d/name,strict=True)
    assert not pdf.metadata and not pdf.attachments and not pdf.is_encrypted
    assert set(pdf.trailer)=={'/Root','/Size'}
    assert set(pdf.root_object)=={'/Type','/Pages'}
    assert pdf.trailer['/Size']==3+3*len(pdf.pages)
    assert len(pdf.pages) >= 2
    for n,p in enumerate(pdf.pages):
        assert not p.extract_text() and set(p)=={'/Type','/Parent','/MediaBox','/Resources','/Contents'}
        assert set(p['/Resources'])=={'/XObject'}
        assert set(p['/Resources']['/XObject'])=={'/I'}
        image=p['/Resources']['/XObject']['/I']
        assert set(image)=={'/Type','/Subtype','/Width','/Height','/ColorSpace','/BitsPerComponent','/Filter'}
        assert image['/ColorSpace']=='/DeviceRGB' and image['/BitsPerComponent']==8
        buf=image.get_data()
        a=np.frombuffer(buf,dtype=np.uint8).reshape(image['/Height'],image['/Width'],3)
        if n==0:
            if name=='out0.pdf':
                assert np.all(a[145:300,160:662,:]==0)
                assert a[10,10,0]>180 and a[10,10,1]<85
                assert a[525:580,:].min()<60
            else: assert np.all(a[65:230,75:800,:]==0)
        assert b'PRIVATE' not in buf and b'PRIVATE' not in (d/name).read_bytes()
    print('PASS pypdf strict, page inventory, pixels, no text, metadata, attachments or annotations',name)

for pad in (8,24):
    a,b=[np.asarray(Image.open(d/f'margin{pad}_{i}.png')) for i in (0,1)]
    print('JPEG RGB difference at margin',pad,'px:',(a!=b).any(axis=2).sum())

# Verify the public regions using parsers independent of the Swift pipeline.
textures=set()
palette = {'':0,'海蓝':0x2055A1,'松绿':0x107066,'朱红':0xD3482A,'鸢紫':0x7452AD,'琥珀':0xD98C16,'白色':0xFFFFFF}
solids = {ink+'纯色' if ink else '纯黑':list(rgb.to_bytes(3,'big')) for ink,rgb in palette.items()}
variants = list(solids) + [ink+t for ink in palette for t in ('胶带','雾墨','飞白','素笺','像素')]
for variant in variants:
    f=d/f'style-{variant}.png'
    im=Image.open(f)
    assert im.mode=='RGB' and not im.info
    pixels=np.asarray(im)
    assert np.all(pixels[0,0]==[255,0,0]) and np.all(pixels[-1,-1]==[0,0,255])
    mask=np.zeros((260,400),dtype=bool)
    mask[62:140,71:259]=True
    mask[78:131,190:291]=True
    if variant in solids:
        assert np.all(pixels[mask] == solids[variant])
    if variant.endswith('像素'):
        # The first complete block of the 188 x 78 selection is 16 x 16.
        assert np.all(pixels[62:78,71:87] == pixels[62,71])
    textures.add(pixels[mask].tobytes())
    original=Image.open(d/'0.png')
    background=Image.new("RGB",original.size,"white")
    background.paste(original,mask=original.getchannel("A"))
    assert np.array_equal(np.asarray(background)[~mask],pixels[~mask])
    other=PdfReader(d/f'style-{variant}.pdf',strict=True)
    assert not other.metadata and not other.attachments and len(other.pages)==2
    assert all(not page.extract_text() and '/Annots' not in page for page in other.pages)
assert len(textures)==42
print('PASS independent check of 42 distinct RGB finishes, all outside pixels and PDF structure')
