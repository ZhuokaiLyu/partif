from pathlib import Path
from PIL import Image, ImageDraw, PngImagePlugin
from reportlab.pdfgen.canvas import Canvas
from pypdf import PdfWriter, PdfReader
import sys
d = Path(sys.argv[1]); d.mkdir(exist_ok=True,parents=True)
for i, value in enumerate(['ALPHA_PRIVATE_83805','BETA_PRIVATE_36150']):
    path = d / str(i)
    im = Image.new('RGBA', (400,260), '#ffffff')
    draw = ImageDraw.Draw(im)
    draw.rectangle((0,0,40,33), fill='#ff0000')
    draw.rectangle((300,200,399,259), fill='#0000ff')
    draw.rectangle((85,80,240,124),fill=['#22ff00','#7900ff'][i])
    draw.text((90,90),value, fill='#000000')
    draw.rectangle((14,155,24,170),fill=(50+i,32,88,0))
    tags = PngImagePlugin.PngInfo(); tags.add_text('Comment', value)
    im.save(path.with_suffix('.png'),pnginfo=tags)
    c=Canvas(str(path.with_suffix('.raw.pdf')),pagesize=(400,260))
    c.setAuthor(value); c.setTitle(value)
    c.setFillColorRGB(1,0,0); c.rect(0,227,40,33,fill=True,stroke=False)
    c.setFillColorRGB(0,0,0); c.drawString(90,162, value)
    c.drawString(20,36,'VISIBLE PUBLIC TEXT')
    c.linkURL('https://example.org/'+value,(5,5,19,19))
    c.showPage()
    c.drawString(40,150,'SECRET OMIT THIS ENTIRE PAGE '+value); c.showPage()
    c.drawString(10,120,'PAGE THREE PUBLIC DATA');c.showPage()
    c.save()
    w=PdfWriter(); w.append(path.with_suffix('.raw.pdf'))
    w.add_attachment('hidden.txt',value.encode())
    w.add_metadata({'/Author':value})
    w.write(path.with_suffix('.pdf'))
    if i==0:
        w2=PdfWriter();w2.append(path.with_suffix('.pdf'));w2.encrypt('test');w2.write(d/'lock.pdf')
        w3=PdfWriter();w3.add_page(PdfReader(path.with_suffix('.pdf')).pages[0].rotate(90)); w3.write(d/'rot.pdf')
        exif=Image.Exif();exif[274]=6;exif[270]=value
        im.convert('RGB').save(d/'rot.jpg', quality=95,exif=exif)
        im.save(d/'single.tiff'); im.save(d/'web.webp')
        im.save(d/'bad.tiff', save_all=True,append_images=[im])
        im.save(d/'bad.png', save_all=True,append_images=[Image.new('RGBA',im.size,'blue')],duration=200,loop=0)
        (d/'text.txt').write_text('本地测试 ABC. 测试文字。\n'*75)
        (d/'corrupt.pdf').write_bytes(b'not PDF')
        (d/'corrupt.png').write_bytes(b'123')
        (d/'fake.docx').write_bytes(b'123')
        (d/'invalid.txt').write_bytes(b'\xff\xff')
# JPEG 4:2:0 compression may propagate differences into adjacent unmasked pixels.
for i in range(2):
    img=Image.new('RGB',(208,176),'white')
    ImageDraw.Draw(img).rectangle((78,62,112,108),fill=['#F91500','#5201E1'][i])
    img.save(d/f'bleed{i}.jpg',quality=61,subsampling=2)
