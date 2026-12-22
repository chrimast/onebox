#!/usr/bin/env python3
"""Optional: MI_BIN=... XRAY_BIN=... python3 tests/xhttp-interop.py (bash, jq, openssl)."""
import json
import os
from contextlib import contextmanager
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
from urllib.parse import parse_qsl, urlsplit

HOST = '127.0.0.1'
ROOT = Path(__file__).resolve().parents[1]
CLI = r"""
set -eo pipefail
umask 077
source ./install.sh
/usr/local/lib/onebox/sing-box() { "$MI_BIN" "$@"; }
CONFIG_DIR=$1 CONFIG_FILE=$1/config.json SECRETS_FILE=$1/.secrets
XRAY_CONFIG_FILE=$1/xray.json HOPPING_FILE=$1/hop CERT_DIR=$1
printf '%s\n' '{"inbounds":[]}' > "$CONFIG_FILE"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 \
    -subj /CN=test.example.org -addext subjectAltName=DNS:test.example.org \
    -keyout "$1/self.key" -out "$1/self.cer"
ss() { :; }
init_base() { :; }
fetch_script() { :; }
ensure_deps() { :; }
backup_config() { :; }
commit_config() { :; }
print_config_detail() { :; }
restart_service() { "$MI_BIN" check -c "$CONFIG_FILE"; }
cli() { parse_cli "$@"; cli_dispatch; }
cli add --protocol xhttp-h3 --tag solo --port "$2" --cert self --sni test.example.org \
    --firewall skip --flow xtls-rprx-vision-udp443 --enc native --enc-auth mlkem768 \
    --padding 220-480 >/dev/null || exit 1
cli links --tag solo --address 127.0.0.1 || exit 1
"""


def generate(tmp, port, mi):
    result = subprocess.run(['bash', '-c', CLI, 'interop', tmp, str(port)], cwd=ROOT,
                            env=dict(os.environ, MI_BIN=mi, HOME=str(tmp), TMPDIR=str(tmp)),
                            capture_output=True, text=True, timeout=30)
    if result.returncode:
        option = next((x for x in ('--flow', '--padding', '--enc') if x in result.stderr), '')
        raise SystemExit(f'CLI add/links failed ({result.returncode}) {option}')
    config = json.loads((tmp / 'config.json').read_text())
    node, = config['inbounds']
    user, = node['users']
    transport = node['transport']
    assert node['type'] == 'vless' and node['listen_port'] == port
    assert node['tls']['alpn'] == ['h3'] and transport['type'] == 'xhttp'
    assert user['flow'] == 'xtls-rprx-vision'
    assert node['decryption'].startswith('mlkem768x25519plus.native.')
    assert transport['x_padding_bytes'] == '220-480'
    node['listen'] = HOST
    (tmp / 'server.json').write_text(json.dumps(config))

    link = urlsplit(result.stdout.strip())
    assert (link.scheme, link.hostname, link.port) == ('vless', HOST, port)
    assert link.username == user['uuid']
    q = dict(parse_qsl(link.query, strict_parsing=True))
    assert q['type'] == 'xhttp' and q['security'] == 'tls' and q['alpn'] == 'h3'
    assert q['flow'] == 'xtls-rprx-vision-udp443'
    assert q['encryption'].startswith('mlkem768x25519plus.native.')
    assert q['path'] == transport['path'] and q['path']
    extra = json.loads(q['extra'])
    assert extra['xPaddingBytes'] == '220-480'
    return {
        'protocol': 'vless',
        'settings': {'vnext': [{'address': link.hostname, 'port': link.port, 'users': [
            {'id': link.username, 'flow': q['flow'], 'encryption': q['encryption']}]}]},
        'streamSettings': {
            'network': q['type'], 'security': q['security'],
            'tlsSettings': {'serverName': q['sni'], 'alpn': [q['alpn']],
                            'disableSystemRoot': True, 'certificates': [
                                {'usage': 'verify', 'certificateFile': str(tmp / 'self.cer')}]},
            'xhttpSettings': {'path': q['path'], 'mode': q['mode'], 'extra': extra},
        },
    }


@contextmanager
def core(binary, config):
    with subprocess.Popen([binary, 'run', '-c', config], cwd=config.parent,
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) as proc:
        try:
            yield proc
        finally:
            proc.terminate()
            try:
                proc.wait(3)
            except subprocess.TimeoutExpired:
                proc.kill()


def bound(kind, port=0):
    sock = socket.socket(type=kind)
    sock.bind((HOST, port))
    sock.settimeout(10)
    return sock


def echo(proxy, tcp, udp, server, client):
    for _ in range(100):
        if server.poll() is not None:
            raise SystemExit('MiChongs exited during startup')
        if client.poll() is not None:
            raise SystemExit('Xray exited during startup')
        try:
            stream = socket.create_connection(proxy, timeout=10)
            break
        except ConnectionRefusedError:
            time.sleep(0.05)
    else:
        raise SystemExit('Xray listener timeout')

    with stream:
        data = os.urandom(64)
        stream.sendall(data)
        with tcp.accept()[0] as peer:
            peer.settimeout(10)
            with peer.makefile('rb') as incoming, stream.makefile('rb') as reply:
                received = incoming.read(len(data))
                assert received == data
                peer.sendall(received)
                assert reply.read(len(data)) == data
    print('xhttp-h3 TCP echo OK')
    with bound(socket.SOCK_DGRAM) as sender:
        sender.connect(proxy)
        data = os.urandom(64)
        sender.send(data)
        received, addr = udp.recvfrom(2048)
        assert received == data
        udp.sendto(received, addr)
        assert sender.recv(2048) == data
    print('xhttp-h3 UDP echo OK')


def main(tmp):
    mi = shutil.which(os.getenv('MI_BIN', 'sing-box'))
    xray = shutil.which(os.getenv('XRAY_BIN', 'xray'))
    if not mi or not xray:
        raise SystemExit('Set MI_BIN and XRAY_BIN to executable paths')
    # Reserve TCP on the H3 port throughout so a TCP fallback cannot work.
    with bound(socket.SOCK_STREAM) as guard, bound(socket.SOCK_STREAM) as tcp:
        port = guard.getsockname()[1]
        with bound(socket.SOCK_DGRAM, port):
            outbound = generate(tmp, port, os.path.abspath(mi))
        target = tcp.getsockname()[1]
        tcp.listen()
        with bound(socket.SOCK_DGRAM, target) as udp:
            with bound(socket.SOCK_STREAM) as listener:
                proxy = listener.getsockname()
                with bound(socket.SOCK_DGRAM, proxy[1]):
                    inbound = {'listen': HOST, 'port': proxy[1], 'protocol': 'dokodemo-door',
                               'settings': {'address': HOST, 'port': target, 'network': 'tcp,udp'}}
                    (tmp / 'client.json').write_text(json.dumps({
                        'inbounds': [inbound], 'outbounds': [outbound]}))
            with core(os.path.abspath(mi), tmp / 'server.json') as server, \
                    core(os.path.abspath(xray), tmp / 'client.json') as client:
                echo(proxy, tcp, udp, server, client)


if __name__ == '__main__':
    if not __debug__:
        raise SystemExit('Run without -O to enable assertions')
    with tempfile.TemporaryDirectory() as directory:
        main(Path(directory).resolve())
