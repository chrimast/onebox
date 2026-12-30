#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
MI_BIN=${1:-${MI_BIN:-sing-box}}
MI_BIN=$(command -v "$MI_BIN") || { echo 'usage: bash tests/kns-mi.sh /path/to/MiChongs/sing-box' >&2; exit 1; }
command -v jq >/dev/null
source ./install.sh
/usr/local/lib/onebox/sing-box() { "$MI_BIN" "$@"; }
tmpdir=$(mktemp -d)
trap 'rm -rf -- "$tmpdir"' EXIT
CONFIG_DIR=$tmpdir CONFIG_FILE=$tmpdir/config.json SECRETS_FILE=$tmpdir/.secrets
XRAY_CONFIG_FILE=$tmpdir/xray.json XRAY_BIN=$tmpdir/no-xray CERT_DIR=$tmpdir/cert HOPPING_FILE=$tmpdir/hop
KNS_STATE_DIR=$tmpdir/kns KNS_INSTANCES_DIR=$tmpdir/kns/instances KNS_CERTS_DIR=$tmpdir/kns/certs
KNS_REQUEST_DIR=$tmpdir KNS_REQUEST_FILE=$tmpdir/request
mkdir -p "$KNS_INSTANCES_DIR" "$KNS_CERTS_DIR"
printf '%s\n' '{"inbounds":[]}' > "$CONFIG_FILE"
stat() { if [[ $2 == %u ]]; then printf '0\n'; else command stat "$@"; fi; }
ensure_deps() { :; }
snapshot_service_state() { printf '0\n' > "$1/service.active"; printf '0\n' > "$1/service.enabled"; }
backup_hopping_files() { :; }
restore_hopping_files() { :; }
clear_hopping_if_present() { :; }
restore_service_state() { :; }
managed_service_state() { printf 'inactive\n'; }
restart_service() { :; }
kns_open_instance_firewall() { :; }
kns_close_instance_firewall() { :; }
kns_close_unused_firewall() { :; }
check_kernel_config() { "$MI_BIN" check -c "$1"; }
ss() { printf '%s\n' "${socket:-}"; }
hopping_rules() { [[ $1 == check && ${fail_rules:-0} == 0 ]]; }
hopping_setup() { touch "$tmpdir/setup"; }
curl() {
    while (( $# )); do
        if [[ $1 == --data-binary ]]; then cp "${2#@}" "$tmpdir/body" || return 1; break; fi
        shift
    done
    [[ ${fail_callback:-0} == 0 ]] && printf 200
}
run() {
    KNS_COMMAND=$1
    jq -n --arg action "$1" --argjson options "$2" --arg id "${id:-n1}" --argjson port "${port:-443}" --arg addr "${addr:-::}" --arg protocol "${proto:-hysteria2}" --arg key "$RANDOM-$RANDOM" '
      {schema:1,jobId:"test",machineUuid:"host",action:$action,idempotencyKey:$key,runtime:{id:"onebox-main"},
       instance:{id:$id,protocol:$protocol,listenPort:$port,listenAddress:$addr,transport:"udp",options:({sni:"test.example.org"}+$options)},
       report:{callback:"https://test.example.org/r",oneTimeToken:("a"*32)}}
      | if $action=="import" or $action=="claim" then .instance.legacyTag="kns-n1" else . end' > "$KNS_REQUEST_FILE" || return 1
    kns_dispatch > "$tmpdir/out"
}
reject() {
    if run "$@"; then echo "unexpected success: $1" >&2; exit 1; fi
    jq -e '.error.code' "$tmpdir/out" >/dev/null
}
a='{"hopPorts":"20000-30000"}'
b='{"hopPorts":"40000-65535","hopInterval":5}'
run install "$a" || { jq '.error' "$tmpdir/out"; exit 1; }
[[ -f $tmpdir/setup ]]
jq -e '."kns-n1"=={start:20000,end:30000,interval:30}' "$HOPPING_FILE" >/dev/null
for file in "$tmpdir/body" "$tmpdir/out"; do
    jq -e '.instances[0].options=={hopPorts:"20000-30000",hopInterval:30}' "$file" >/dev/null
done
run install "$a"
jq -e '.instances[0].changed==false' "$tmpdir/out" >/dev/null
for opts in '{"hopPorts":"0-2"}' '{"hopPorts":"1-443"}' '{"hopPorts":"2-2"}' '{"hopPorts":"2-65536"}' '{"hopInterval":30}' '{"hopPorts":23}' '{"hopPorts":"2-3","hopInterval":"5"}' '{"hopPorts":"2-3","hopInterval":4}' '{"hopPorts":"2-3","hopInterval":5.5}' '{"hopPorts":"2-3","hopInterval":3601}'; do
    reject reconfigure "$opts"
done
addr=127.0.0.1 reject reconfigure "$a"
proto=tuic reject reconfigure "$a"
id=n2 port=444 reject install "$a"
id=n2 port=20000 reject install '{}'
reject claim '{}'
reject import '{}'
if hopping_configure kns-n1 off || del_config kns-n1; then exit 1; fi
cp "$HOPPING_FILE" "$tmpdir/old"
cp "$KNS_INSTANCES_DIR/n1.json" "$tmpdir/manifest"
fail_callback=1 reject reconfigure "$b"
fail_rules=1 reject reconfigure "$b"
cmp "$HOPPING_FILE" "$tmpdir/old"
cmp "$KNS_INSTANCES_DIR/n1.json" "$tmpdir/manifest"
run disable '{}'
jq -e '.=={}' "$HOPPING_FILE" >/dev/null
socket='UNCONN 0 0 *:20000 *:*' reject enable '{}'
run enable '{}'
cmp "$HOPPING_FILE" "$tmpdir/old"
run reconfigure "$b"
jq -e '."kns-n1".interval==5' "$HOPPING_FILE" >/dev/null
run reconfigure '{}'
jq -e '.=={}' "$HOPPING_FILE" >/dev/null
jq -e '.instances[0].options.hopPorts==null' "$tmpdir/body" >/dev/null
run reconfigure '{"hopPorts":"1-2","hopInterval":3600}'
fail_callback=1 reject uninstall '{}'
jq -e '."kns-n1".interval==3600' "$HOPPING_FILE" >/dev/null
run uninstall '{}'
jq -e '.=={}' "$HOPPING_FILE" >/dev/null
run install '{}'
run uninstall '{}'
printf 'KNS HY2 hopping OK\n'
