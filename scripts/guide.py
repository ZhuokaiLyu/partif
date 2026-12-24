"""Make the offline, script-free installation guide from docs/Install.md."""
import base64
from html import escape
from pathlib import Path
import re
import sys

docs = Path(__file__).resolve().parents[1] / "docs"
english = sys.argv[2:] == ["en"]
page = ['''<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
<title>Partif · 在 Mac 上安装</title>
<style>
body{background:#f7f8f5;color:#19342e;font:17px/1.78 -apple-system,"PingFang SC",sans-serif;margin:0 auto;max-width:820px;padding:42px 6vw 72px}
header{font-weight:750;letter-spacing:2px;color:#12654e}header span{color:#c44924}
h1,h2{line-height:1.3;letter-spacing:-.02em}h1{font-size:clamp(31px,5vw,45px);margin:16px 0}
h2{margin:38px 0 12px;padding-top:22px;border-top:1px solid #ccdad3;font-size:24px;break-after:avoid}
a{color:#006850;text-underline-offset:4px}strong{font-weight:650}img{width:100%;height:auto;border-radius:12px;display:block;margin:18px 0;break-inside:avoid}
pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#143931;color:#fafffa;padding:16px;border-radius:10px;font-size:15px}
p{margin:.75em 0;overflow-wrap:anywhere}@media print{body{font-size:14px;padding:0}img{max-height:345px;object-fit:contain}}
</style><header>PARTIF <span> / </span> MAC &nbsp; 5.1 RC18</header><main>''']
if english:
    page[0] = page[0].replace('lang="zh-CN"', 'lang="en"').replace("在 Mac 上安装", "Install on macOS")
for block in (docs/('Install.en.md' if english else 'Install.md')).read_text().strip().split('\n\n'):
    image = re.fullmatch(r'!\[(.*?)\]\(([\w.-]+)\)',block)
    if image:
        alt, name = image.groups()
        fmt = 'svg+xml' if name.endswith('.svg') else 'png'
        data = base64.b64encode((docs/name).read_bytes()).decode()
        page.append(f'<img src="data:image/{fmt};base64,{data}" alt="{escape(alt)}">')
    elif block.startswith('```sh'):
        page.append('<pre>'+escape(block[5:-3].strip())+'</pre>')
    else:
        tag = 'h2' if block.startswith('## ') else 'h1' if block.startswith('# ') else 'p'
        text = re.sub(r'\*\*(.+?)\*\*',r'<strong>\1</strong>',escape(block.lstrip('# ')))
        text = re.sub(r'\[(.*?)\]\((https://[^)]+)\)',r'<a href="\2">\1</a>',text)
        page.append(f'<{tag}>{text}</{tag}>')
page.append('</main></html>')
with Path(sys.argv[1]).open('x', encoding='utf-8') as output:
    output.write('\n'.join(page))
