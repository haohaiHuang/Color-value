"""Single-request screenshot importer for the native Studio application."""
import base64
import io
import json
import shutil
import sys
import tempfile
import warnings
from pathlib import Path

import providers
from PIL import Image, ImageOps

# The prototype has a separate workbench/build.py. The packaged entry point
# stages the auto-study modules alongside this file.
if not getattr(sys, 'frozen', False):
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'auto-study'))
from build import assemble, png
from generate import prompt_for, request

MAX_IMAGE = 12 * 1024 * 1024
MAX_BASE64 = 4 * ((MAX_IMAGE + 2) // 3)
# A JSON encoder may escape "/" in base64, doubling its encoded size.
MAX_REQUEST = 2 * MAX_BASE64 + 64 * 1024
FAILURE = '未能生成可编辑的样稿。请检查模型连接或改试清晰的界面截图。'


def import_screenshot(payload):
    engine = payload['engine']
    if engine not in ('pi', 'codex', 'cloud'):
        raise ValueError('invalid engine')
    encoded = payload['image']
    if not isinstance(encoded, str) or not 1 <= len(encoded) <= MAX_BASE64:
        return dict(error='请选择小于 12 MB 的图片。')
    raw = base64.b64decode(encoded, validate=True)
    if not 1 <= len(raw) <= MAX_IMAGE:
        return dict(error='请选择小于 12 MB 的图片。')

    # Pillow may warn on very large dimensions before we enforce our stricter
    # pixel limit. Do not emit application or provider information to logs.
    with warnings.catch_warnings():
        warnings.simplefilter('ignore', Image.DecompressionBombWarning)
        with Image.open(io.BytesIO(raw), formats=['PNG', 'JPEG', 'WEBP']) as image:
            if image.width * image.height > 24_000_000:
                return dict(error='请先缩小到 2400 万像素以内。')
            image = ImageOps.exif_transpose(image)
            image.thumbnail((1600, 1600))
            rgba = image.convert('RGBA')
            source = Image.new('RGB', rgba.size, 'white')
            source.paste(rgba, mask=rgba.getchannel('A'))

    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        path = folder / 'input.png'
        source.save(path)
        if engine == 'cloud':
            settings = [payload[name] for name in ('endpoint', 'model', 'key')]
            if not all(isinstance(value, str) for value in settings):
                raise ValueError('invalid provider setting')
            w, h = source.size
            run = providers.request(*settings, path, w, h, prompt_for(w, h))
        else:
            if not shutil.which(engine):
                return dict(error='未找到所选本机服务。')
            run = request(engine, path, folder, live=True, local_model=payload.get('localModel'))
        variant = assemble(run, source)
    return dict(run=variant, source=png(source))


def main():
    try:
        data = sys.stdin.buffer.read(MAX_REQUEST + 1)
        if len(data) > MAX_REQUEST:
            result = dict(error='请选择小于 12 MB 的图片。')
        else:
            result = import_screenshot(json.loads(data))
    except Exception:
        # Errors and model output can contain credentials or user data.
        result = dict(error=FAILURE)
    sys.stdout.buffer.write(json.dumps(result, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
    sys.stdout.buffer.write(b'\n')


if __name__ == '__main__':
    main()
