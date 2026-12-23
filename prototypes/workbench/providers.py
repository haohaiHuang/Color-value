"""One explicitly selected OpenAI-compatible vision request over public HTTPS."""
import base64
import http.client
import ipaddress
import json
import socket
import ssl
import threading
import time
from urllib.parse import urlsplit

TIMEOUT = 120
MAX_RESPONSE = 2 * 1024 * 1024


def ascii_value(value, limit):
    if not value or len(value) > limit or value.strip() != value or any(
            not 32 <= ord(char) <= 126 for char in value):
        raise ValueError('invalid provider setting')
    return value


def public_address(value):
    address = ipaddress.ip_address(value)
    if isinstance(address, ipaddress.IPv6Address):
        # Exclude mapped, transition and NAT64 addresses as well as local IPv6.
        if address not in ipaddress.ip_network('2000::/3') or address.sixtofour or address.teredo:
            return False
    return address.is_global and not (
        address.is_multicast or address.is_reserved or address.is_loopback or
        address.is_link_local or address.is_unspecified or address.is_private)


def resolve_endpoint(endpoint):
    url = urlsplit(ascii_value(endpoint, 2048))
    if (url.scheme != 'https' or not url.hostname or url.username is not None or
            url.password is not None or url.query or url.fragment or
            '?' in endpoint or '#' in endpoint or '\\' in endpoint or
            not url.path.endswith('/chat/completions') or
            '%' in url.hostname or ' ' in endpoint):
        raise ValueError('invalid endpoint')
    port = url.port if url.port is not None else 443
    if not 1 <= port <= 65535:
        raise ValueError('invalid port')
    addresses = socket.getaddrinfo(url.hostname, port, type=socket.SOCK_STREAM)
    if not addresses or any(
            family not in (socket.AF_INET, socket.AF_INET6) or
            not public_address(sockaddr[0]) or
            (family == socket.AF_INET6 and sockaddr[3])
            for family, _, _, _, sockaddr in addresses):
        raise ValueError('endpoint is not public')
    return url, port, addresses[0]


class PinnedHTTPSConnection(http.client.HTTPSConnection):
    """Connect directly to the checked address, verify TLS for the URL host."""
    def __init__(self, host, port, address):
        super().__init__(host, port, timeout=TIMEOUT, context=ssl.create_default_context())
        self.address = address

    def connect(self):
        family, kind, proto, _, sockaddr = self.address
        with socket.socket(family, kind, proto) as sock:
            sock.settimeout(self.timeout)
            sock.connect(sockaddr)
            self.sock = self._context.wrap_socket(sock, server_hostname=self.host)


def request(endpoint, model, key, img, width, height, prompt):
    model = ascii_value(model, 256)
    key = ascii_value(key, 4096)
    url, port, address = resolve_endpoint(endpoint)
    image = 'data:image/png;base64,' + base64.b64encode(img.read_bytes()).decode('ascii')
    body = json.dumps({
        'model': model,
        'messages': [{'role': 'user', 'content': [
            {'type': 'text', 'text': prompt},
            {'type': 'image_url', 'image_url': {'url': image}},
        ]}],
        'stream': False,
    }).encode()
    connection = PinnedHTTPSConnection(url.hostname, port, address)
    start = time.monotonic()
    deadline = None
    try:
        connection.connect()
        transport = connection.sock

        def abort():
            try:
                transport.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass

        # A slow response must not keep the single importer busy indefinitely.
        # Socket timeouts alone only bound the time between reads.
        deadline = threading.Timer(TIMEOUT, abort)
        deadline.daemon = True
        deadline.start()
        connection.request('POST', url.path, body=body, headers={
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ' + key,
            'Accept': 'application/json',
        })
        with connection.getresponse() as response:
            # http.client does not follow redirects or read proxy settings.
            if response.status != 200:
                raise ValueError('provider request failed')
            raw = response.read(MAX_RESPONSE + 1)
            if len(raw) > MAX_RESPONSE:
                raise ValueError('provider response too large')
        content = json.loads(raw)['choices'][0]['message']['content']
        if not isinstance(content, str) or not content.strip():
            raise ValueError('invalid provider response')
        return dict(engine='cloud', model=model, format='svg', width=width,
                    height=height, seconds=round(time.monotonic() - start, 2),
                    output=content)
    finally:
        if deadline is not None:
            deadline.cancel()
        connection.close()
