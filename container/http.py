import json
import os
import select
import socket
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import quote, urlencode


def link(row):
    node, client = row['inbound'], row['client']
    host = os.environ['address']
    if ':' in host:
        host = f'[{host}]'
    user = os.environ['uuid']
    tag = quote(os.environ['prefix'] + '-' + row['protocol'] + '-' + node['tag'], safe='')
    if row['protocol'] == 'ws':
        domain = os.environ['address']
        params = urlencode(dict(encryption='none', security='tls', sni=domain, fp='chrome',
                                type='ws', host=domain, path='/'))
        return f'vless://{user}@{host}:443?{params}#{tag}\n'
    if node['type'] == 'socks':
        user = quote(node['users'][0]['username'], safe='') + ':' + user
        return f"socks5://{user}@{host}:{node['listen_port']}#{tag}\n"
    query = {}
    tls = client.get('tls') or {}
    if tls.get('security') == 'reality':
        query.update(security='reality', sni=tls['sni'], pbk=tls['publicKey'],
                     sid=tls['shortId'], fp='chrome')
    elif tls:
        query.update(sni=tls['sni'], insecure=int(tls['allowInsecure']),
                     allowInsecure=int(tls['allowInsecure']))
    if node['type'] == 'vless':
        transport = node.get('transport', {})
        query.update(encryption=client.get('encryption', 'none'), type=transport.get('type', 'tcp'))
        if transport:
            query.update(path=transport['path'], mode=transport['mode'])
            if 'x_padding_bytes' in transport:
                query['extra'] = json.dumps({'xPaddingBytes': transport['x_padding_bytes']}, separators=(',', ':'))
        flow = client.get('credential', {}).get('flow') or node['users'][0].get('flow')
        if flow:
            query['flow'] = flow
        if node['tls'].get('certificate_path'):
            query.update(security='tls', alpn=node['tls']['alpn'][0])
    return f"{node['type']}://{user}@{host}:{node['listen_port']}?{urlencode(query)}#{tag}\n"


with open('/etc/onebox/clients') as records:
    rows = sorted(map(json.loads, records), key=lambda row: row['protocol'] != 'ws')
    links = ''.join(map(link, rows)).encode()


class Handler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass  # 请求路径含凭据

    rbufsize = 0  # Do not buffer bytes following the upgrade request.

    def upgrade(self):
        key = self.headers.get('Sec-WebSocket-Key')
        if not key or self.headers.get('Sec-WebSocket-Version') != '13':
            self.send_error(400)
            return
        try:
            with socket.create_connection(('127.0.0.1', int(os.environ['WS_BACKEND'])), 5) as core:
                core.sendall(('GET / HTTP/1.1\r\nHost: localhost\r\nConnection: Upgrade\r\n'
                              'Upgrade: websocket\r\nSec-WebSocket-Version: 13\r\n'
                              f'Sec-WebSocket-Key: {key}\r\n\r\n').encode('ascii'))
                peers = {core: self.connection, self.connection: core}
                while True:
                    ready, _, _ = select.select(list(peers), [], [], 300)
                    if not ready:
                        return
                    for src in ready:
                        data = src.recv(65536)
                        if not data:
                            return
                        peers[src].sendall(data)
        except (OSError, UnicodeError):
            return

    def do_GET(self):
        if (self.path == '/' and 'WS_BACKEND' in os.environ
                and self.headers.get('Upgrade', '').lower() == 'websocket'):
            return self.upgrade()
        if self.path == '/':
            body = b'OK\n'
        elif self.path == '/' + os.environ['uuid']:
            body = links
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header('Content-Type', 'text/plain; charset=utf-8')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)


ThreadingHTTPServer(('0.0.0.0', int(os.environ['PORT'])), Handler).serve_forever()
