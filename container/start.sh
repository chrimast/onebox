#!/bin/bash
set -e
cd /opt/onebox
source ./install.sh
fail() { echo "OneBox: $1" >&2; exit 1; }
[[ $uuid =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ ]] || fail '请设置随机 uuid'
export PORT=${PORT:-3000}
address=${DOMAIN:-${cdnym:-}}
[[ $address =~ ^[a-zA-Z0-9.:-]+$ ]] || fail '请设置 DOMAIN 为域名或 IP'
export prefix=${name:-${NAME:-OneBox}}
valid_port() { [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 )); }
valid_port "$PORT" || fail 'PORT 无效'
mkdir -p "$KNS_INSTANCES_DIR"
used=":$PORT:"
case ${ippz:-4} in
    4) KNS_LISTEN_ADDR=0.0.0.0 ;;
    6) KNS_LISTEN_ADDR=:: ;;
    *) fail 'ippz 仅支持 4 或 6' ;;
esac
KNS_HANDSHAKE_PORT=443
KNS_UP_MBPS=0 KNS_DOWN_MBPS=0
KNS_XHTTP_MODE=auto KNS_ENC_MODE=none
KNS_SNI=${reym:-$DEFAULT_SELF_SNI}
[[ $KNS_SNI =~ ^[A-Za-z0-9.-]+$ ]] || fail 'reym 无效'
: > "$CONFIG_DIR/clients"
for key in vlpt xhpt hypt anpt arpt sopt xupt xcpt; do
    [[ -v $key ]] || continue
    KNS_INSTANCE_ID=$key KNS_TAG=$key KNS_NETWORK=tcp KNS_SECURITY=tls KNS_FLOW=''
    KNS_INSTANCE_FILE="$KNS_INSTANCES_DIR/$key.json"
    KNS_LISTEN_PORT=${!key}
    if [[ ! $KNS_LISTEN_PORT ]]; then
        KNS_LISTEN_PORT=$(jq -er '.client.listen.port' "$KNS_INSTANCE_FILE" 2>/dev/null || shuf -i 10000-65535 -n1)
    fi
    valid_port "$KNS_LISTEN_PORT" || fail "$key 端口无效"
    [[ $used != *":$KNS_LISTEN_PORT:"* ]] || fail "$key 端口重复"
    used+="$KNS_LISTEN_PORT:"
    case $key in
        vlpt) KNS_PROTOCOL=vless KNS_SECURITY=reality KNS_FLOW=xtls-rprx-vision ;;
        xhpt) KNS_PROTOCOL=vless-xhttp KNS_SECURITY=reality ;;
        hypt) KNS_PROTOCOL=hysteria2 KNS_NETWORK=udp ;;
        anpt) KNS_PROTOCOL=anytls ;;
        arpt) KNS_PROTOCOL=anytls KNS_SECURITY=reality ;;
        sopt|xupt|xcpt)
            insecure=false
            if [[ $key == sopt ]]; then
                KNS_PROTOCOL=socks5
                nodes=$(socks_inbounds "$key" "$KNS_LISTEN_ADDR" "$KNS_LISTEN_PORT" "$uuid")
            else
                KNS_PROTOCOL=xhttp-h3
                [[ $key != xcpt ]] || KNS_PROTOCOL=xhttp-h23
                kns_prepare_certificate || fail "$key 证书生成失败"
                [[ $KNS_CERT_SECURE == true ]] || insecure=true
                nodes=$(xhttp_tls_inbounds "$key" "$KNS_LISTEN_ADDR" "$KNS_LISTEN_PORT" "$uuid" \
                    "$KNS_PROTOCOL" "$KNS_CERT" "$KNS_KEY")
            fi
            jq -c --arg proto "$KNS_PROTOCOL" --arg sni "$KNS_SNI" --argjson skip "$insecure" '
              .[] | {protocol:$proto,inbound:.,client:{listen:{port:.listen_port},
                tls:(if .tls then {sni:$sni,allowInsecure:$skip} else null end)}}' \
                <<< "$nodes" >> "$CONFIG_DIR/clients"
            jq '{client:{listen:{port:.[0].listen_port}}}' <<< "$nodes" > "$KNS_INSTANCE_FILE.new"
            mv "$KNS_INSTANCE_FILE.new" "$KNS_INSTANCE_FILE"
            continue ;;

    esac
    KNS_INBOUND='' KNS_CLIENT=''
    kns_generate_node 2>/dev/null || fail "$key 生成失败"
    [[ $KNS_INBOUND && $KNS_CLIENT ]] || fail "主脚本暂不支持 $key"
    # 每个协议保存独立状态，供主脚本在重启时恢复密钥和路径。
    printf '%s\n' "$KNS_INBOUND" "$KNS_CLIENT" | jq -es --arg proto "$KNS_PROTOCOL" '
      {protocol:$proto,inbound:.[0],client:.[1]} |
      if .inbound.type=="vless" then .inbound.users[0].uuid=env.uuid
      else .inbound.users[0].password=env.uuid end |
      .client.credential.value=env.uuid' > "$KNS_INSTANCE_FILE.new"
    mv "$KNS_INSTANCE_FILE.new" "$KNS_INSTANCE_FILE"
    jq -c . "$KNS_INSTANCE_FILE" >> "$CONFIG_DIR/clients"
done
unset WS_BACKEND
case ${WS:-0} in
    1)
        export WS_BACKEND=3001
        while [[ $used == *":$WS_BACKEND:"* ]]; do ((++WS_BACKEND)); done
        jq -cn '{protocol:"ws",client:{},inbound:{type:"vless",tag:"ws",listen:"127.0.0.1",
            listen_port:(env.WS_BACKEND|tonumber),users:[{uuid:env.uuid}],transport:{type:"ws",path:"/"}}}' \
            >> "$CONFIG_DIR/clients" ;;
    0) ;;
    *) fail 'WS 仅支持 0 或 1' ;;
esac
[[ -s $CONFIG_DIR/clients ]] || fail '请至少选择一个协议'
jq -s '{log:{level:"error"},inbounds:map(.inbound)}' "$CONFIG_DIR/clients" > "$CONFIG_FILE"
check_kernel_config "$CONFIG_FILE" >/dev/null 2>&1 || fail '内核配置检查失败'
export address
python3 -I http.py &
web=$!
/usr/local/lib/onebox/sing-box run -c "$CONFIG_FILE" >/dev/null 2>&1 &
core=$!
cleanup() { kill "$web" "$core" 2>/dev/null || :; wait || :; }
trap cleanup EXIT
trap 'exit 0' TERM INT
wait -n || :
fail '内核或订阅服务退出'
