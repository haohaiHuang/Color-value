"""Optional loopback-only importer. Serve saved examples without sending anything."""
import io
import json
import secrets
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from PIL import Image, ImageOps
from build import assemble, png
from generate import root, request

HOST = '127.0.0.1:49369'
TOKEN = secrets.token_urlsafe(24)
busy = threading.Lock()

class Handler(BaseHTTPRequestHandler):
    def send(self, status, data, kind='application/json'):
        if isinstance(data, dict):
            data=json.dumps(data,ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header('Content-Type',kind+'; charset=utf-8')
        self.send_header('Cache-Control','no-store')
        self.send_header('X-Frame-Options','DENY')
        self.send_header('X-Content-Type-Options','nosniff')
        self.send_header('Content-Security-Policy',"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
        self.send_header('Content-Length',str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.headers.get('Host')!=HOST or self.path not in ('/','/Auto-Study.html'):
            return self.send(404,{})
        page=(root.parent/'Auto-Study.html').read_bytes()
        self.send(200,page.replace(b'<!--LIVE-->',('<meta name="import-token" content="'+TOKEN+'">').encode()),'text/html')

    def do_POST(self):
        if (self.path not in ('/generate/pi','/generate/codex') or
            self.headers.get('Host')!=HOST or self.headers.get('Origin')!='http://'+HOST or
            self.headers.get('X-Import')!=TOKEN):
            return self.send(403,{})
        length=self.headers.get('Content-Length','')
        if not length.isdecimal() or not 1<=int(length)<=12*1024*1024:
            return self.send(413,dict(error='请选择小于 12 MB 的图片。'))
        if not busy.acquire(blocking=False):
            return self.send(409,dict(error='已有一张图正在生成，请稍后再试。'))
        try:
            self.connection.settimeout(20)
            raw=self.rfile.read(int(length))
            with Image.open(io.BytesIO(raw),formats=['PNG','JPEG','WEBP']) as image:
                if image.width*image.height>24_000_000:
                    return self.send(413,dict(error='请先缩小到 2400 万像素以内。'))
                image=ImageOps.exif_transpose(image)
                image.thumbnail((1600,1600))
                rgba=image.convert('RGBA')
                source=Image.new('RGB',rgba.size,'white')
                source.paste(rgba,mask=rgba.getchannel('A'))
            with tempfile.TemporaryDirectory() as tmp:
                folder=Path(tmp)
                path=folder/'input.png'
                source.save(path)
                run=request(self.path.split('/')[-1],path,folder,live=True)
                variant=assemble(run,source)
            self.send(200,dict(run=variant,source=png(source)))
        except (BrokenPipeError,ConnectionResetError):
            pass
        except Exception as exc:
            print('Import failed:',type(exc).__name__,flush=True)
            self.send(422,dict(error='未能生成可编辑的样稿。请检查模型连接或改试清晰的界面截图。'))
        finally:
            busy.release()

if __name__=='__main__':
    print('http://'+HOST+'/',flush=True)
    ThreadingHTTPServer(('127.0.0.1',49369),Handler).serve_forever()
