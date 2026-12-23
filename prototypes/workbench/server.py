"""Serve the workbench locally and reuse the isolated screenshot importer."""
import io
import shutil
import sys
import tempfile
from http.server import ThreadingHTTPServer
from pathlib import Path

import providers

IMPORTER = Path(__file__).resolve().parent.parent / 'auto-study'
sys.path.insert(0, str(IMPORTER))
import server as importer
from generate import prompt_for
from PIL import Image, ImageOps

HOST = '127.0.0.1:49370'
PAGE = Path(__file__).resolve().parent.parent / 'Studio-Workbench.html'


class Handler(importer.Handler):
    # Paths and headers may contain user-supplied data.
    def log_message(self, *args):
        pass

    def do_GET(self):
        if self.headers.get_all('Host') != [HOST] or self.path not in ('/', '/Studio-Workbench.html'):
            return self.send(404, {})
        page = PAGE.read_bytes()
        token = '<meta name="import-token" content="' + importer.TOKEN + '">'
        services = ','.join(engine for engine in ('codex', 'pi') if shutil.which(engine))
        meta = '<meta name="local-services" content="' + services + '">'
        self.send(200, page.replace(b'<!--LIVE-->', token.encode()).replace(
            b'<!--SERVICES-->', meta.encode()), 'text/html')

    def do_POST(self):
        if (self.headers.get_all('Host') != [HOST] or
                self.headers.get_all('Origin') != ['http://' + HOST] or
                self.path not in ('/generate/pi', '/generate/codex', '/generate/cloud') or
                self.headers.get_all('X-Import') != [importer.TOKEN]):
            return self.send(403, {})
        length = self.headers.get('Content-Length', '')
        if (self.headers.get_all('Content-Length') != [length] or
                self.headers.get('Transfer-Encoding') is not None or
                not length.isdecimal() or len(length) > 8 or not 1 <= int(length) <= 12 * 1024 * 1024):
            return self.send(413, dict(error='请选择小于 12 MB 的图片。'))
        if not importer.busy.acquire(blocking=False):
            return self.send(409, dict(error='已有一张图正在生成，请稍后再试。'))
        try:
            self.connection.settimeout(20)
            raw = self.rfile.read(int(length))
            with Image.open(io.BytesIO(raw), formats=['PNG', 'JPEG', 'WEBP']) as image:
                if image.width * image.height > 24_000_000:
                    return self.send(413, dict(error='请先缩小到 2400 万像素以内。'))
                image = ImageOps.exif_transpose(image)
                image.thumbnail((1600, 1600))
                rgba = image.convert('RGBA')
                source = Image.new('RGB', rgba.size, 'white')
                source.paste(rgba, mask=rgba.getchannel('A'))
            with tempfile.TemporaryDirectory() as tmp:
                folder = Path(tmp)
                path = folder / 'input.png'
                source.save(path)
                engine = self.path.split('/')[-1]
                if engine == 'cloud':
                    w, h = source.size
                    headers = [self.headers.get_all(name) for name in ('X-Endpoint', 'X-Model', 'X-Api-Key')]
                    if any(not values or len(values) != 1 for values in headers):
                        raise ValueError('invalid provider setting')
                    run = providers.request(*(values[0] for values in headers),
                                            path, w, h, prompt_for(w, h))
                else:
                    if not shutil.which(engine):
                        raise ValueError('local service unavailable')
                    run = importer.request(engine, path, folder, live=True)
                variant = importer.assemble(run, source)
            self.send(200, dict(run=variant, source=importer.png(source)))
        except Exception:
            try:
                self.send(422, dict(error='未能生成可编辑的样稿。请检查模型连接或改试清晰的界面截图。'))
            except OSError:
                pass
        finally:
            importer.busy.release()


if __name__ == '__main__':
    print('http://' + HOST + '/', flush=True)
    ThreadingHTTPServer(('127.0.0.1', 49370), Handler).serve_forever()
