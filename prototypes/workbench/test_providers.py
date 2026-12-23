"""Local-only provider contract checks; no external requests or CLI processes."""
import contextlib
import http.client
import importlib.util
import io
import json
import socket
import sys
import tempfile
import threading
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
spec = importlib.util.spec_from_file_location('workbench_server', HERE / 'server.py')
server = importlib.util.module_from_spec(spec)
spec.loader.exec_module(server)
providers = server.providers

KEY = 'fake-test-key-for-unit-tests'
ENDPOINT = 'https://example.test/v1/chat/completions'
PUBLIC = (socket.AF_INET, socket.SOCK_STREAM, socket.IPPROTO_TCP, '',
          ('93.184.216.34', 443))
SVG = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 6">'
       '<rect width="8" height="6" fill="#123456" data-name="背景" '
       'onclick="evil()"/></svg>')
REAL_DNS = socket.getaddrinfo


def fake_dns(host, port, *args, **kwargs):
    if host == '127.0.0.1':
        return REAL_DNS(host, port, *args, **kwargs)
    if host == 'example.test':
        return [PUBLIC]
    raise AssertionError('Unexpected DNS resolution')


class LocalModelTests(unittest.TestCase):
    def test_selected_agent_and_model(self):
        from generate import request
        with tempfile.TemporaryDirectory() as tmp, patch('generate.subprocess.run') as run:
            folder = Path(tmp)
            image = folder / 'test.png'
            Image.new('RGB', (8, 6)).save(image)
            run.return_value = SimpleNamespace(returncode=0, stdout=json.dumps({
                'type': 'message_end', 'message': {'role': 'assistant', 'content': [{'type': 'text', 'text': SVG}]}}))
            for chosen, provider, model in [('GLM/org/vision', 'GLM', 'org/vision'),
                                            ('deepseek-flash', 'deepseek', 'deepseek-flash')]:
                request('pi', image, folder, live=True, local_model=chosen)
                cmd = run.call_args.args[0]
                self.assertEqual(cmd[cmd.index('--provider') + 1], provider)
                self.assertEqual(cmd[cmd.index('--model') + 1], model)
            request('codex', image, folder, live=True, local_model='org/vision')
            cmd = run.call_args.args[0]
            self.assertEqual(cmd[cmd.index('-m') + 1], 'org/vision')
            run.reset_mock()
            for invalid in ['GLM/--bad', 'bad:provider/m', 'GLM/']:
                with self.assertRaises(ValueError):
                    request('pi', image, folder, live=True, local_model=invalid)
            run.assert_not_called()


class ProviderTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.page = Path(cls.temp.name) / 'page.html'
        cls.page.write_text('<!--LIVE--><!--SERVICES-->', encoding='utf-8')
        cls.httpd = server.ThreadingHTTPServer(('127.0.0.1', 0), server.Handler)
        cls.host = '127.0.0.1:' + str(cls.httpd.server_port)
        cls.stack = contextlib.ExitStack()
        cls.stack.enter_context(patch.object(server, 'HOST', cls.host))
        cls.stack.enter_context(patch.object(server, 'PAGE', cls.page))
        cls.thread = threading.Thread(target=cls.httpd.serve_forever, daemon=True)
        cls.thread.start()
        buffer = io.BytesIO()
        Image.new('RGBA', (8, 6), (10, 20, 30, 0)).save(buffer, format='PNG')
        cls.image = buffer.getvalue()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()
        cls.thread.join()
        cls.stack.close()
        cls.temp.cleanup()

    def call(self, path='/', body=None, **overrides):
        headers = {'Host': self.host, 'Origin': 'http://' + self.host,
                   'X-Import': server.importer.TOKEN, 'X-Endpoint': ENDPOINT,
                   'X-Model': 'vision-model', 'X-Api-Key': KEY}
        headers.update(overrides)
        conn = http.client.HTTPConnection('127.0.0.1', self.httpd.server_port, timeout=5)
        try:
            conn.request('GET' if body is None else 'POST', path, body, headers)
            with conn.getresponse() as response:
                return response.status, response.read().decode(), response.getheader('Cache-Control')
        finally:
            conn.close()

    def cloud(self, **kwargs):
        return self.call('/generate/cloud', self.image, **kwargs)

    @contextlib.contextmanager
    def mocked_cloud(self, status=200, data=None, addresses=None):
        with patch.object(providers.socket, 'getaddrinfo', side_effect=(
                fake_dns if addresses is None else
                lambda host, port, *args, **kw: (
                    REAL_DNS(host, port, *args, **kw) if host == '127.0.0.1' else addresses))), \
                patch.object(providers, 'PinnedHTTPSConnection') as factory, \
                patch.object(server.importer, 'request') as cli:
            connection = factory.return_value
            response = connection.getresponse.return_value.__enter__.return_value
            response.status = status
            response.read.return_value = (
                json.dumps({'choices': [{'message': {'content': SVG}}]}).encode()
                if data is None else data)
            yield factory, connection, response, cli

    def test_detection_and_get_guards(self):
        for available, expected in [((), ''), (('pi',), 'pi'),
                                    (('codex', 'pi'), 'codex,pi')]:
            with self.subTest(available=available), patch.object(
                    server.shutil, 'which', side_effect=lambda x: '/fake/' + x if x in available else None):
                for page in ('/', '/Studio-Workbench.html'):
                    status, content, cache = self.call(page)
                    self.assertEqual(status, 200)
                    self.assertIn(f'<meta name="local-services" content="{expected}">', content)
                    self.assertIn(server.importer.TOKEN, content)
                    self.assertEqual(cache, 'no-store')
        self.assertEqual(self.call('/', Host='wrong.test')[0], 404)
        self.assertEqual(self.call('/other')[0], 404)

    def test_post_guards(self):
        with self.mocked_cloud() as (factory, _, _, cli):
            for path in ('/generate/pi', '/generate/codex', '/generate/cloud'):
                for hdr in ({'Host': 'wrong.test'}, {'Origin': 'https://evil.test'},
                            {'X-Import': 'wrong'}):
                    with self.subTest(path=path, headers=hdr):
                        self.assertEqual(self.call(path, self.image, **hdr)[0], 403)
            self.assertEqual(self.call('/generate/other', self.image)[0], 403)
            factory.assert_not_called()
            cli.assert_not_called()

    def test_local_routes_use_existing_cli_and_cleaning(self):
        for engine in ('pi', 'codex'):
            if engine == 'pi':
                event = {'type': 'message_end', 'message': {'role': 'assistant',
                         'content': [{'type': 'text', 'text': SVG}]}}
            else:
                event = {'type': 'item.completed', 'item': {'type': 'agent_message', 'text': SVG}}
            def run(cmd, **kwargs):
                self.assertEqual(cmd[0], engine)
                self.assertIn('input.png', [x.lstrip('@') for x in cmd])
                with Image.open(kwargs['cwd'] / 'input.png') as image:
                    self.assertEqual(image.getpixel((0, 0)), (255, 255, 255))
                return SimpleNamespace(stdout=json.dumps(event), returncode=0)
            with self.subTest(engine=engine), patch.object(server.shutil, 'which', return_value='/fake/' + engine), \
                    patch('generate.subprocess.run', side_effect=run) as cli, \
                    patch.object(providers, 'request') as cloud:
                status, content, _ = self.call('/generate/' + engine, self.image)
                self.assertEqual(status, 200)
                self.assertNotIn('onclick', content)
                cli.assert_called_once()
                cloud.assert_not_called()
        with patch.object(server.shutil, 'which', return_value=None), patch.object(server.importer, 'request') as cli:
            for engine in ('pi', 'codex'):
                self.assertEqual(self.call('/generate/' + engine, self.image)[0], 422)
            cli.assert_not_called()

    def test_cloud_request_and_cleaning(self):
        with self.mocked_cloud() as (factory, connection, response, cli):
            status, content, cache = self.cloud()
            self.assertEqual(status, 200)
            result = json.loads(content)
            self.assertEqual(result['run']['model'], 'vision-model')
            self.assertEqual(result['run']['layers'][0]['color'], '#123456')
            self.assertNotIn('onclick', content)
            self.assertNotIn(KEY, content)
            self.assertEqual(cache, 'no-store')
            factory.assert_called_once_with('example.test', 443, PUBLIC)
            args, kwargs = connection.request.call_args
            self.assertEqual(args, ('POST', '/v1/chat/completions'))
            self.assertEqual(kwargs['headers']['Authorization'], 'Bearer ' + KEY)
            payload = json.loads(kwargs['body'])
            self.assertEqual(payload['model'], 'vision-model')
            self.assertFalse(payload['stream'])
            blocks = payload['messages'][0]['content']
            self.assertEqual(blocks[0]['text'], server.prompt_for(8, 6))
            self.assertEqual(blocks[1]['image_url']['url'], result['source'])
            response.read.assert_called_once_with(providers.MAX_RESPONSE + 1)
            connection.request.assert_called_once()
            connection.close.assert_called_once()
            cli.assert_not_called()

    def test_invalid_image_and_headers_do_not_send(self):
        with self.mocked_cloud() as (factory, _, _, cli):
            self.assertEqual(self.call('/generate/cloud', b'not an image')[0], 422)
            for headers in ({'X-Api-Key': ''}, {'X-Model': 'modél'}, {'X-Model': ''}):
                self.assertEqual(self.cloud(**headers)[0], 422)
            factory.assert_not_called()
            cli.assert_not_called()

    def test_error_and_redirect_responses_do_not_leak_or_retry(self):
        cases = [(302, KEY.encode()), (401, KEY.encode()), (200, KEY.encode()),
                 (200, b'x' * (providers.MAX_RESPONSE + 1)),
                 (200, json.dumps({'choices': [{'message': {'content':
                        SVG.replace('</svg>', '<script>bad()</script></svg>')}}]}).encode())]
        for status, data in cases:
            with self.subTest(status=status, length=len(data)), self.mocked_cloud(
                    status, data) as (factory, connection, response, cli):
                code, content, _ = self.cloud()
                self.assertEqual(code, 422)
                self.assertNotIn(KEY, content)
                self.assertIn('error', json.loads(content))
                factory.assert_called_once()
                connection.request.assert_called_once()
                connection.close.assert_called_once()
                cli.assert_not_called()
                if status != 200:
                    response.read.assert_not_called()

    def test_transport_failure_does_not_echo_exception_or_retry(self):
        with self.mocked_cloud() as (factory, connection, _, cli), \
                contextlib.redirect_stderr(io.StringIO()) as stderr, \
                contextlib.redirect_stdout(io.StringIO()) as stdout:
            connection.request.side_effect = ConnectionResetError(KEY)
            status, content, _ = self.cloud()
            self.assertEqual(status, 422)
            self.assertNotIn(KEY, content + stderr.getvalue() + stdout.getvalue())
            factory.assert_called_once()
            connection.request.assert_called_once()
            connection.close.assert_called_once()
            cli.assert_not_called()

    def test_non_https_and_malformed_endpoints(self):
        for endpoint in ('http://example.test/v1/chat/completions',
                         'https://user:pass@example.test/v1/chat/completions',
                         ENDPOINT + '?secret=' + KEY, ENDPOINT + '#fragment',
                         ENDPOINT + '?', ENDPOINT + '#',
                         'https://example.test/v1/models'):
            with self.subTest(endpoint=endpoint), self.mocked_cloud() as (factory, _, _, cli):
                status, content, _ = self.cloud(**{'X-Endpoint': endpoint})
                self.assertEqual(status, 422)
                self.assertNotIn(KEY, content)
                factory.assert_not_called()
                cli.assert_not_called()

    def test_private_dns_rejected_even_with_public_answer(self):
        for private in ('127.0.0.1', '10.0.0.2', '100.64.0.1', '169.254.169.254',
                        '192.168.0.1', '224.0.0.1', '::1', '::ffff:127.0.0.1',
                        '64:ff9b::7f00:1', '2002:7f00:1::', 'fe80::1', 'fc00::1'):
            family = socket.AF_INET6 if ':' in private else socket.AF_INET
            sockaddr = (private, 443, 0, 0) if family == socket.AF_INET6 else (private, 443)
            bad = (family, socket.SOCK_STREAM, socket.IPPROTO_TCP, '', sockaddr)
            with self.subTest(private=private), self.mocked_cloud(
                    addresses=[PUBLIC, bad]) as (factory, _, _, cli):
                self.assertEqual(self.cloud()[0], 422)
                factory.assert_not_called()
                cli.assert_not_called()

    def test_tls_pins_sockaddr_and_preserves_hostname(self):
        context = MagicMock()
        with patch.object(providers.ssl, 'create_default_context', return_value=context), \
                patch.object(providers.socket, 'socket') as socket_factory, \
                patch.object(providers.socket, 'getaddrinfo') as dns:
            transport = socket_factory.return_value.__enter__.return_value
            conn = providers.PinnedHTTPSConnection('example.test', 443, PUBLIC)
            conn.connect()
            socket_factory.assert_called_once_with(*PUBLIC[:3])
            transport.connect.assert_called_once_with(PUBLIC[4])
            context.wrap_socket.assert_called_once_with(transport, server_hostname='example.test')
            dns.assert_not_called()


if __name__ == '__main__':
    unittest.main()
