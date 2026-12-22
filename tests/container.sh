#!/bin/bash
# Run inside the image with networking disabled.
set -Eeuo pipefail
trap 'printf "failure at line %s\n" "$LINENO" >&2' ERR
cd /opt/onebox
bin=/usr/local/lib/onebox/sing-box
export uuid=$("$bin" generate uuid) DOMAIN=test.example.org PORT=3000
if msg=$(xcpt='' timeout 3 bash start.sh 2>&1); then exit 1; fi
[[ $msg == *xcpt*xhpt*xupt* ]]
if msg=$(xhpt=3000 timeout 3 bash start.sh 2>&1); then exit 1; fi
[[ $msg == *端口重复* ]]
if msg=$(xupt=21002 xupt_padding=50-10 timeout 3 bash start.sh 2>&1); then exit 1; fi
[[ $msg == *xupt_padding* ]]
export xhpt_enc=xorpub xhpt_enc_auth=mlkem768 xhpt_padding=50-100 xhpt_flow=xtls-rprx-vision-udp443
export xupt_enc=native xupt_padding=120 xupt_flow=none
export sopt=21001 xupt=21002 xhpt=21002 WS=1
bash start.sh &
server=$!
trap 'kill "$server" ${client:-} 2>/dev/null || :' EXIT
base=http://127.0.0.1:3000
for i in {1..100}; do
    kill -0 "$server"
    curl -fs "$base/" >/dev/null && break
    sleep .1
done
sub=$(curl -fs "$base/$uuid")
[[ $sub == "vless://$uuid@$DOMAIN:443?"*type=ws*path=%2F* ]]
[[ $sub == *"socks5://sopt:$uuid@${DOMAIN}:21001#"* ]]
python3 -I - 3<<<"$sub" <<'PY'
import json, os
from urllib.parse import urlsplit, parse_qsl
links = [urlsplit(line.strip()) for line in os.fdopen(3)]
pair = [dict(parse_qsl(link.query)) for link in links if link.port == 21002]
assert len(pair) == 2
xh, xu = pair
assert xh['security'] == 'reality' and xh['pbk'] and xh['sid']
assert xh['flow'] == 'xtls-rprx-vision-udp443'
assert xh['encryption'].startswith('mlkem768x25519plus.xorpub.') and len(xh['encryption']) > 500
assert json.loads(xh['extra'])['xPaddingBytes'] == '50-100'
assert xu['security'] == 'tls' and xu['alpn'] == 'h3' and 'flow' not in xu
assert xu['encryption'].startswith('mlkem768x25519plus.native.')
assert json.loads(xu['extra'])['xPaddingBytes'] == '120'
with open('/etc/onebox/config.json') as f:
    nodes = {n['tag']: n for n in json.load(f)['inbounds']}
assert nodes['xhpt']['users'][0]['flow'] == 'xtls-rprx-vision'
with open('/etc/onebox/h3.json', 'w') as f:
    json.dump(dict(type='vless', server='127.0.0.1', server_port=21002, uuid=os.environ['uuid'],
                   encryption=xu['encryption'], tls=dict(enabled=True, insecure=True,
                   server_name=xu['sni'], alpn=[xu['alpn']]), transport=dict(type=xu['type'],
                   path=xu['path'], mode=xu['mode'], x_padding_bytes=json.loads(xu['extra'])['xPaddingBytes'])), f)
PY
[[ $(curl -fs --noproxy '' -x "socks5://sopt:$uuid@127.0.0.1:21001" "$base/") == OK ]]
jq -n '{inbounds:[{type:"socks",listen:"127.0.0.1",listen_port:21004}],
    outbounds:[{type:"vless",server:"127.0.0.1",server_port:3000,uuid:env.uuid,
    transport:{type:"ws",path:"/"}}]}' > /etc/onebox/client.json
"$bin" run -c /etc/onebox/client.json >/dev/null 2>&1 &
client=$!
[[ $(curl -fs --retry 3 --retry-connrefused --max-time 5 --noproxy '' -x socks5://127.0.0.1:21004 "$base/") == OK ]]
kill "$client"
wait "$client" || :
jq '.outbounds=[input]' /etc/onebox/client.json /etc/onebox/h3.json > /etc/onebox/h3-client.json
"$bin" run -c /etc/onebox/h3-client.json >/dev/null 2>&1 &
client=$!
[[ $(curl -fs --retry 2 --retry-connrefused --max-time 5 --noproxy '' -x socks5://127.0.0.1:21004 "$base/") == OK ]]
printf 'xupt OK\n'
kill "$client" "$server"
wait "$client" || :
wait "$server"
unset client xhpt_enc xhpt_enc_auth xhpt_padding xhpt_flow xupt_enc xupt_padding xupt_flow WS sopt
xhpt='' xupt='' bash start.sh &
server=$!
for i in {1..100}; do
    kill -0 "$server"
    curl -fs "$base/" >/dev/null && break
    sleep .1
done
sub=$(curl -fs "$base/$uuid")
[[ $sub != *flow=* && $sub != *extra=* ]]
[[ $(grep -c ':21002?.*encryption=none' <<< "$sub") == 2 ]]
printf 'container OK\n'
