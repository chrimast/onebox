#!/bin/bash
set -e
cd /opt/onebox
source ./install.sh
fail() { echo "OneBox: $1" >&2; exit 1; }
[[ ! -v xcpt ]] || fail 'xcpt 已停用，请移除该变量并分别选择 xhpt (Reality TCP) 和 xupt (TLS H3 UDP)'
[[ $uuid =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ ]] || fail '请设置随机 uuid'
export PORT=${PORT:-3000}
address=${DOMAIN:-${cdnym:-}}
[[ $address =~ ^[a-zA-Z0-9.:-]+$ ]] || fail '请设置 DOMAIN 为域名或 IP'
export prefix=${name:-${NAME:-OneBox}}
valid_port() { [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 <= 65535 )); }
valid_port "$PORT" || fail 'PORT 无效'
mkdir -p "$KNS_INSTANCES_DIR"
used=":tcp/$PORT:"
case ${ippz:-4} in
    4) KNS_LISTEN_ADDR=0.0.0.0 ;;
    6) KNS_LISTEN_ADDR=:: ;;
    *) fail 'ippz 仅支持 4 或 6' ;;
esac
KNS_HANDSHAKE_PORT=443
KNS_UP_MBPS=0 KNS_DOWN_MBPS=0
KNS_XHTTP_MODE=auto
xhttp_options() {
    local enc=${1}_enc auth=${1}_enc_auth pad=${1}_padding flow=${1}_flow
    KNS_ENC_MODE=${!enc:-none} KNS_ENC_AUTH=${!auth:-x25519}
    KNS_PADDING=${!pad:-off} client_flow=${!flow:-none}
    case $KNS_ENC_MODE in none|native|xorpub|random) ;; *) fail "$enc 无效" ;; esac
    case $KNS_ENC_AUTH in x25519|mlkem768) ;; *) fail "$auth 无效" ;; esac
    if [[ $KNS_PADDING != off ]]; then
        [[ $KNS_PADDING =~ ^([0-9]{1,5})(-([0-9]{1,5}))?$ ]] || fail "$pad 无效"
        [[ ! ${BASH_REMATCH[3]} ]] || [ "${BASH_REMATCH[1]}" -le "${BASH_REMATCH[3]}" ] || fail "$pad 范围无效"
    fi
    case $client_flow in
        none) client_flow='' ;;
        xtls-rprx-vision|xtls-rprx-vision-udp443) KNS_FLOW=xtls-rprx-vision ;;
        *) fail "$flow 无效" ;;
    esac
}
KNS_SNI=${reym:-$DEFAULT_SELF_SNI}
[[ $KNS_SNI =~ ^[A-Za-z0-9.-]+$ ]] || fail 'reym 无效'
: > "$CONFIG_DIR/clients"
for key in vlpt xhpt hypt anpt arpt sopt xupt; do
    [[ -v $key ]] || continue
    KNS_INSTANCE_ID=$key KNS_TAG=$key KNS_NETWORK=tcp KNS_SECURITY=tls KNS_FLOW=''
    KNS_INSTANCE_FILE="$KNS_INSTANCES_DIR/$key.json"
    KNS_LISTEN_PORT=${!key}
    if [[ ! $KNS_LISTEN_PORT ]]; then
        KNS_LISTEN_PORT=$(jq -er '.client.listen.port' "$KNS_INSTANCE_FILE" 2>/dev/null || shuf -i 10000-65535 -n1)
    fi
    valid_port "$KNS_LISTEN_PORT" || fail "$key 端口无效"
    case $key in hypt|xupt) KNS_NETWORK=udp ;; esac
    endpoint=$KNS_NETWORK/$KNS_LISTEN_PORT
    [[ $used != *":$endpoint:"* ]] || fail "$key 端口重复"
    used+="$endpoint:"
    KNS_INBOUND='' KNS_CLIENT='' KNS_XHTTP_PATH='' client_flow=''
    case $key in xhpt|xupt) xhttp_options "$key" ;; esac
    case $key in
        vlpt) KNS_PROTOCOL=vless KNS_SECURITY=reality KNS_FLOW=xtls-rprx-vision ;;
        xhpt) KNS_PROTOCOL=vless-xhttp KNS_SECURITY=reality ;;
        hypt) KNS_PROTOCOL=hysteria2 KNS_NETWORK=udp ;;
        anpt) KNS_PROTOCOL=anytls ;;
        arpt) KNS_PROTOCOL=anytls KNS_SECURITY=reality ;;
        sopt)
            KNS_PROTOCOL=socks5
            KNS_INBOUND=$(socks_inbounds "$key" "$KNS_LISTEN_ADDR" "$KNS_LISTEN_PORT" "$uuid" | jq -ce '.[0]')
            KNS_CLIENT=$(jq -cn --argjson p "$KNS_LISTEN_PORT" '{listen:{port:$p}}') ;;
        xupt)
            # 使用与 Reality 相同的 XHTTP 状态格式，保留旧 H3 的路径。
            KNS_PROTOCOL=xhttp-h3
            kns_prepare_certificate || fail "$key 证书生成失败"
            KNS_PROTOCOL=vless-xhttp
            KNS_XHTTP_PATH="/$uuid-xu"
            KNS_INBOUND=$(jq -cn --arg addr "$KNS_LISTEN_ADDR" --argjson port "$KNS_LISTEN_PORT" \
                --arg flow "$KNS_FLOW" --arg cert "$KNS_CERT" --arg key "$KNS_KEY" '
                {type:"vless",tag:"xupt",listen:$addr,listen_port:$port,users:[{uuid:env.uuid,flow:$flow}],
                 tls:{enabled:true,certificate_path:$cert,key_path:$key,alpn:["h3"]}}')
            KNS_CLIENT='{}'
            kns_mi_xhttp || fail "$key 生成失败"
            KNS_CLIENT=$(jq -c --arg sni "$KNS_SNI" --argjson secure "$KNS_CERT_SECURE" '
                .listen.transport="udp" | .tls={security:"tls",sni:$sni,allowInsecure:($secure|not)}' <<< "$KNS_CLIENT") ;;
    esac
    if [[ ! $KNS_INBOUND ]]; then
        kns_generate_node 2>/dev/null || fail "$key 生成失败"
    fi
    if [[ $client_flow ]]; then
        KNS_CLIENT=$(jq -c --arg flow "$client_flow" '.credential.flow=$flow' <<< "$KNS_CLIENT")
    fi
    [[ $KNS_INBOUND && $KNS_CLIENT ]] || fail "主脚本暂不支持 $key"
    # 每个协议保存独立状态，供主脚本在重启时恢复密钥和路径。
    printf '%s\n' "$KNS_INBOUND" "$KNS_CLIENT" | jq -es --arg proto "$KNS_PROTOCOL" '
      {protocol:$proto,inbound:.[0],client:.[1]} |
      if .inbound.type=="socks" then . elif .inbound.type=="vless" then .inbound.users[0].uuid=env.uuid
      else .inbound.users[0].password=env.uuid end |
      .client.credential.value=env.uuid' > "$KNS_INSTANCE_FILE.new"
    mv "$KNS_INSTANCE_FILE.new" "$KNS_INSTANCE_FILE"
    jq -c 'if .inbound.tag=="xupt" then .protocol="xhttp-h3" else . end' "$KNS_INSTANCE_FILE" >> "$CONFIG_DIR/clients"
done
unset WS_BACKEND
case ${WS:-0} in
    1)
        export WS_BACKEND=3001
        while [[ $used == *":tcp/$WS_BACKEND:"* ]]; do ((++WS_BACKEND)); done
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
