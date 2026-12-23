"""Take a static SVG description and its one input screenshot. No original assets."""
import base64, io, json, re, sys, tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np
from PIL import Image, ImageColor, ImageDraw
from scipy import ndimage
from generate import prepare, root

NS = 'http://www.w3.org/2000/svg'
TAGS = set('svg g rect path line circle ellipse polyline polygon text tspan'.split())
ATTRS = set('width height viewBox x y dx dy x1 y1 x2 y2 r rx ry cx cy points d transform fill fill-rule stroke stroke-width stroke-linecap stroke-linejoin stroke-dasharray stroke-dashoffset fill-opacity stroke-opacity opacity font-family font-size font-weight font-style text-anchor dominant-baseline alignment-baseline letter-spacing word-spacing'.split())

def png(image):
    out = io.BytesIO()
    image.save(out, 'PNG')
    return 'data:image/png;base64,' + base64.b64encode(out.getvalue()).decode()

def extract(source, node):
    x, y, w, h = (round(float(node.get(k, '0'))) for k in ('x','y','width','height'))
    if not (0 <= x < x+w <= source.width and 0 <= y < y+h <= source.height and w*h < source.width*source.height*.9):
        raise ValueError('素材超出截图范围')
    patch = source.crop((x,y,x+w,y+h)).convert('RGBA')
    cut = node.get('data-cutout') == 'yes'
    if cut:
        # Only clear the perimeter-connected matte. Reconstruct neutral shadows
        # as partial black so that the old page color is not baked in.
        rgb = np.asarray(patch)[:,:,:3].astype(np.int16)
        edge = np.zeros((h,w), dtype=bool)
        edge[[0,-1],:] = True
        edge[:,[0,-1]] = True
        bg = np.median(rgb[edge],axis=0)
        distance = np.abs(rgb-bg).max(axis=-1)
        # A light subject can be nearly as bright as the paper. A shadow
        # should also retain the paper's channel proportions.
        scale = (rgb @ bg) / max(1, bg @ bg)
        shade = np.abs(rgb-scale[:,:,None]*bg).max(axis=-1)<=2.5
        outside = ndimage.binary_propagation(edge & (distance<=6) & shade,mask=(distance<=45) & shade)
        rgba = np.array(patch)
        dark = (bg-rgb).mean(axis=-1)
        rgba[outside,:3] = 0
        rgba[outside,3] = np.clip(255*dark[outside]/max(1,bg.mean()),0,255).round().astype('uint8')
        patch = Image.fromarray(rgba)
    elif float(node.get('rx',0))>0:
        alpha = Image.new('L',(w,h))
        ImageDraw.Draw(alpha).rounded_rectangle((0,0,w-1,h-1),float(node.get('rx')),fill=255)
        patch.putalpha(alpha)
    elif x>0 and y>0 and x+w<source.width and y+h<source.height:
        # Original opaque corners on a rounded card should follow its page.
        rgba=np.array(patch)
        for i,j in [(0,0),(0,h-1),(w-1,0),(w-1,h-1)]:
            px=x+i+(-1 if i==0 else 1)
            py=y+j+(-1 if j==0 else 1)
            bg=source.getpixel((px,py))
            if source.getpixel((px,y+j))!=bg or source.getpixel((x+i,py))!=bg:continue
            mask=(rgba[:,:,:3]==bg).all(axis=-1)
            if mask[j,i]:
                seed=np.zeros_like(mask);seed[j,i]=True
                region=ndimage.binary_propagation(seed,mask=mask)
                if region.sum()<.02*w*h:rgba[region,3]=0
        patch=Image.fromarray(rgba)
    return patch,dict(name=node.get('data-photo'),box=[x,y,w,h],cut=cut)

def paints_text(node):
    """Does this fill actually reach any glyph, including inherited spans?"""
    if (node.text or '').strip():
        return True
    return any((child.tail or '').strip() or
               ('fill' not in child.attrib and paints_text(child))
               for child in node)

def text_color(value):
    if value.lower() in ('currentcolor', 'initial'):
        return '#000000'
    try:
        color = ImageColor.getrgb(value)
    except ValueError:
        return None
    if len(color) == 3:
        return '#%02X%02X%02X' % color
    return None

def assemble(run, source):
    raw = re.sub(r'^```(?:svg|xml|html)?\s*|\s*```$', '', run['output'].strip(),flags=re.I)
    if len(raw)>160000 or re.search(r'<!\s*(?:DOCTYPE|ENTITY)',raw,re.I):
        raise ValueError('无法读取生成图')
    doc = ET.fromstring(raw)
    w,h = source.size
    if doc.tag not in ('svg','{'+NS+'}svg') or [float(i) for i in doc.get('viewBox','').replace(',',' ').split()]!=[0,0,w,h]:
        raise ValueError('画布与输入尺寸不符')
    layers = {}
    photos = []
    def clean(el,level=0,inherited='#000000'):
        tag=el.tag.removeprefix('{'+NS+'}')
        if tag not in TAGS or (tag=='svg' and level) or level>16:
            raise ValueError('不支持的图元')
        if el.get('data-photo'):
            if len(photos)>=8 or tag!='rect' or len(el) or (el.text or '').strip():raise ValueError('素材标注无效')
            patch,meta=extract(source,el)
            photos.append(meta)
            return ET.Element('image', dict(zip(['x','y','width','height'],map(str,meta['box']))), href=png(patch))
        attrs={}
        for k,v in el.attrib.items():
            if k in ATTRS:
                if re.search(r'url|\\|[<>{};]',v,re.I):raise ValueError('不支持的属性')
                if k in ('stroke','fill') and not re.fullmatch(r'#[0-9a-fA-F]{3,8}|none|transparent|[a-zA-Z]+',v):
                    raise ValueError('颜色格式无效')
                attrs[k]=v
        if not level:attrs.update(xmlns=NS,width=str(w),height=str(h))
        # A missing label must not make otherwise visible text unpaintable.
        fill = attrs.get('fill', inherited)
        if fill.lower() == 'inherit':
            fill = inherited
        label = (el.get('data-name') or '').strip()
        is_text = tag in ('text', 'tspan')
        if is_text and (tag == 'text' or 'fill' in attrs or label):
            if paints_text(el):
                color = text_color(fill)
                if color:
                    attrs['fill'] = color
                    label = label or '文字 · ' + ' '.join(''.join(el.itertext()).split())[:32]
            else:
                label = ''
        for key,prop in [('data-name','fill'),('data-line','stroke')]:
            name=label if prop=='fill' else (el.get(key) or '').strip()
            value=attrs.get(prop,'')
            if name and re.fullmatch(r'#[0-9a-fA-F]{6}',value):
                info=layers.setdefault(name,dict(id=len(layers),name=name,color=value.upper(),parts=0))
                info['parts']+=1
                attrs['data-'+prop]=str(info['id'])
        out=ET.Element(tag,attrs)
        out.text=el.text
        for child in el:
            sub=clean(child,level+1,fill)
            sub.tail=child.tail
            out.append(sub)
        return out
    svg=ET.tostring(clean(doc),encoding='unicode')
    if not layers:raise ValueError('没有可调对象')
    return dict(svg=svg,photos=photos,layers=list(layers.values()),model=run['model'],seconds=run['seconds'],width=w,height=h)

def samples():
    with tempfile.TemporaryDirectory() as tmp:
        prepare(Path(tmp))
        sources={k:Image.open((root if k=='E' else Path(tmp))/(k+'.png')).convert('RGB') for k in 'ABCDE'}
        results={}
        for path in sorted((root/'runs').glob('*.json')):
            run=json.loads(path.read_text())
            results[path.stem]=assemble(run,sources[run['scene']])
        return dict(originals={k:png(v) for k,v in sources.items()},runs=results)

if __name__=='__main__':
    data=samples()
    if len(data['runs'])!=10:raise ValueError('Expected 10 runs')
    payload=json.dumps(data,ensure_ascii=False,separators=(',',':')).replace('<',r'\u003c')
    if len(sys.argv)>1:
        Path(sys.argv[1]).write_text(payload)
    else:
        template=(root/'review.html').read_text()
        (root.parent/'Auto-Study.html').write_text(template.replace('<!--DATA-->',payload))
