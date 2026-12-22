#!/bin/bash
# Run inside the image with networking disabled.
set -Eeuo pipefail
trap 'printf "failure at line %s\n" "$LINENO" >&2' ERR
cd /opt/onebox
bin=/usr/local/lib/onebox/sing-box
export uuid=$("$bin" generate uuid) DOMAIN=test.example.org PORT=3000
export sopt=21001 xupt=21002 xcpt=21003 WS=1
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
[[ $sub == *":21002?"*security=tls*alpn=h3*type=xhttp*path=* ]]
[[ $sub == *":21003?"*alpn=h2*$'\n'*":21003?"*alpn=h3* ]]
[[ $(curl -fs --noproxy '' -x "socks5://sopt:$uuid@127.0.0.1:21001" "$base/") == OK ]]
jq -n '{inbounds:[{type:"socks",listen:"127.0.0.1",listen_port:21004}],
    outbounds:[{type:"vless",server:"127.0.0.1",server_port:3000,uuid:env.uuid,
    transport:{type:"ws",path:"/"}}]}' > /etc/onebox/client.json
"$bin" run -c /etc/onebox/client.json >/dev/null 2>&1 &
client=$!
[[ $(curl -fs --retry 3 --retry-connrefused --max-time 5 --noproxy '' -x socks5://127.0.0.1:21004 "$base/") == OK ]]
for tag in xupt xcpt xcpt:h3; do
    kill "$client"
    wait "$client" || :
    jq --arg tag "$tag" '.inbounds[] | select(.tag==$tag) |
      {inbounds:[{type:"socks",listen:"127.0.0.1",listen_port:21004}],
       outbounds:[{type:"vless",server:"127.0.0.1",server_port:.listen_port,uuid:env.uuid,
         tls:{enabled:true,insecure:true,server_name:env.DOMAIN,alpn:[.tls.alpn[0]]},transport:.transport}]}' \
        /etc/onebox/config.json > /etc/onebox/client.json
    "$bin" run -c /etc/onebox/client.json >/dev/null 2>&1 &
    client=$!
    [[ $(curl -fs --retry 2 --retry-connrefused --max-time 5 --noproxy '' -x socks5://127.0.0.1:21004 "$base/") == OK ]]
    printf '%s OK\n' "$tag"
done
printf 'container OK\n'
