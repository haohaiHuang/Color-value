"""Build a portable workbench from the six editable SVG templates."""
import base64
import io
import json
from pathlib import Path
from xml.etree import ElementTree as ET

from PIL import Image

here = Path(__file__).resolve().parent
ET.register_namespace('', 'http://www.w3.org/2000/svg')


def artwork(file, name, favorites):
    doc = ET.parse(here / file).getroot()
    layers = {}
    for node in doc.iter():
        if node.tag == '{http://www.w3.org/2000/svg}image':
            image = (here / node.get('href')).read_bytes()
            node.set('href', 'data:image/jpeg;base64,' + base64.b64encode(image).decode())
        for attr, prop in [('data-name', 'fill'), ('data-line', 'stroke')]:
            label = node.attrib.pop(attr, None)
            if label:
                role = layers.setdefault(label, dict(name=label, id=len(layers)))
                node.set('data-' + prop, str(role['id']))
    return dict(name=name, svg=ET.tostring(doc, encoding='unicode'), layers=list(layers.values()),
                width=int(doc.get('width')), height=int(doc.get('height')), favorites=favorites)


def build():
    img = Image.open(here.parent.parent/'Resources'/'Courtyard.png').convert('RGB')
    img.thumbnail((900,800))
    buf = io.BytesIO()
    img.save(buf, 'JPEG', quality=92)
    photo = 'data:image/jpeg;base64,' + base64.b64encode(buf.getvalue()).decode()
    scenes = [
        artwork('notes.svg', '笔记应用', ['card', 'title', 'summary', 'paper', 'heading']),
        artwork('music.svg', '音乐播放器', ['play', 'cover', 'sun', 'song', 'player']),
        artwork('sync.svg', '文件同步', ['retry', 'retry-label', 'progress', 'warning', 'page']),
        artwork('sales.svg', '数据看板', ['page', 'series', 'baseline', 'change', 'sales']),
        artwork('architecture.svg', '建筑手记', ['paper', 'heading', 'issue', 'caption', 'body']),
        artwork('citrus.svg', '柑橘市集', ['paper', 'orange', 'heading', 'leaf', 'slice']),
    ]
    data = dict(scenes=scenes, photo=photo)
    payload=json.dumps(data,ensure_ascii=False,separators=(',',':')).replace('<',r'\u003c')
    template=(here/'workbench.html').read_text().replace('/*STYLE*/',(here/'workbench.css').read_text())
    # LXGW WenKai Regular 1.530, web subset U+62FE U+8272. See Resources/StudioBrand/OFL.txt.
    font = (here.parent.parent/'Resources/StudioBrand/Title.woff2').read_bytes()
    template = template.replace('/*TITLE_FONT*/', base64.b64encode(font).decode())
    page=template.replace('<!--DATA-->',payload).replace('/*APP*/',(here/'workbench.js').read_text())
    (here.parent/'Studio-Workbench.html').write_text(page)

if __name__=='__main__':
    build()
