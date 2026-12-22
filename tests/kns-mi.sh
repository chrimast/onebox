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
kns_callback() { [[ ${fail_callback:-0} == 0 ]]; }
resolve_reality_sni() { printf -v "$1" '%s' selected.example.org; }
run() {
    KNS_COMMAND=$1
    jq -n --arg action "$1" --argjson port "$2" --argjson options "$3" --argjson runtime "$4" '
      {schema:1,jobId:"test",machineUuid:"host",action:$action,idempotencyKey:($action+($port|tostring)),runtime:$runtime,
       instance:{id:"n1",protocol:"vless-xhttp",listenPort:$port,transport:"tcp",options:({security:"reality"}+$options)},
       report:{callback:"https://test.example.org/r",oneTimeToken:("a"*32)}}
      | if $action=="import" or $action=="claim" then .instance.legacyTag="legacy" else . end' > "$KNS_REQUEST_FILE" || return 1
    kns_dispatch
}
main='{"id":"onebox-main","engine":"sing-box"}'
run install 24443 '{}' '{"id":"onebox-main"}' || exit 1
run install 24443 '{}' "$main" | jq -e '.instances[0].changed==false' >/dev/null
"$MI_BIN" check -c "$CONFIG_FILE"
jq -e '.runtimeId=="onebox-main" and .inbound.type=="vless" and .inbound.transport.type=="xhttp" and
 .inbound.transport.x_padding_bytes=="100-1000" and .inbound.transport.path==.client.transport.path and
 .inbound.tls.server_name=="selected.example.org" and .inbound.users[0].flow==.client.credential.flow and
 (.inbound.decryption|startswith("mlkem768x25519plus.native.")) and (.client.encryption|startswith("mlkem768x25519plus.native."))' "$KNS_INSTANCE_FILE" >/dev/null
kns_status | jq -e '.runtime.engine=="sing-box" and .instance.installed' >/dev/null
kns_discover | jq -e '.instances[0] | .managed and .protocol=="vless-xhttp"' >/dev/null
cp "$KNS_INSTANCE_FILE" "$tmpdir/original"
cp "$CONFIG_FILE" "$tmpdir/config.old"
cp "$SECRETS_FILE" "$tmpdir/secrets.old"
if fail_callback=1 run reconfigure 24444 '{}' "$main" > "$tmpdir/failure"; then exit 1; fi
jq -e '.error.code=="callback_failed"' "$tmpdir/failure" >/dev/null
cmp "$tmpdir/original" "$KNS_INSTANCE_FILE"
cmp "$CONFIG_FILE" "$tmpdir/config.old"
cmp "$SECRETS_FILE" "$tmpdir/secrets.old"
run reconfigure 24444 '{}' "$main" || exit 1
jq -se '.[0].client.credential==.[1].client.credential and .[0].client.encryption==.[1].client.encryption and
 .[0].inbound.tls==.[1].inbound.tls and .[0].inbound.transport==.[1].inbound.transport' "$tmpdir/original" "$KNS_INSTANCE_FILE" >/dev/null
! grep -q '_24443=' "$SECRETS_FILE" || exit 1
grep -q '^REALITY_PUB_24444=' "$SECRETS_FILE"
run disable 24444 '{}' "$main" || exit 1
jq -e '.inbounds==[]' "$CONFIG_FILE" >/dev/null
run enable 24444 '{}' "$main" || exit 1
run reconfigure 24445 '{"xhttpPath":"/api","xhttpMode":"stream-up","flow":"","paddingBytes":"off","encryption":"xorpub","encryptionAuth":"mlkem768","sni":"manual.example.org","handshakePort":8443}' "$main" || exit 1
jq -e '.inbound.transport=={type:"xhttp",path:"/api",mode:"stream-up"} and .inbound.tls.server_name=="manual.example.org" and .inbound.tls.reality.handshake.server_port==8443 and
 .client.credential.flow==null and .inbound.users[0].flow==null and (.client.encryption|startswith("mlkem768x25519plus.xorpub.") and length>500)' "$KNS_INSTANCE_FILE" >/dev/null
run reconfigure 24446 '{"encryption":"none"}' "$main" || exit 1
jq -e '.client.encryption=="none"' "$KNS_INSTANCE_FILE" >/dev/null
run uninstall 24446 '{}' "$main" || exit 1
[[ ! -f $KNS_INSTANCE_FILE && ! -s $SECRETS_FILE ]]
jq -e '.inbounds==[]' "$CONFIG_FILE" >/dev/null
cp "$tmpdir/secrets.old" "$SECRETS_FILE"
jq '.inbounds[0].tag="legacy"' "$tmpdir/config.old" > "$CONFIG_FILE"
kns_discover | jq -e '.instances[0] | .importable and .protocol=="vless-xhttp"' >/dev/null
run import 24443 '{}' "$main" || exit 1
jq -e --slurpfile original "$tmpdir/original" '.legacyTag=="legacy" and .encryption==$original[0].client.encryption and .transport==$original[0].client.transport' <<< "$KNS_CLIENT" >/dev/null
run claim 24443 '{}' "$main" || exit 1
run uninstall 24443 '{}' "$main" || exit 1
xray='{"engine":"xray","id":"onebox-xray"}'
kns_prepare_xray() { echo 'unexpected Xray install' >&2; return 1; }
if run install 24443 '{}' "$xray" > "$tmpdir/failure"; then exit 1; fi
jq -e '.error.code=="unsupported_protocol"' "$tmpdir/failure" >/dev/null
jq '.runtimeId="onebox-xray" | .inbound={protocol:"vless",tag:.tag,streamSettings:{network:"xhttp"}}' "$tmpdir/original" > "$KNS_INSTANCE_FILE"
jq '{inbounds:[.inbound]}' "$KNS_INSTANCE_FILE" > "$XRAY_CONFIG_FILE"
kns_status | jq -e '.runtime.engine=="xray" and .instance.installed' >/dev/null
if run uninstall 24443 '{}' "$main" > "$tmpdir/failure"; then exit 1; fi
jq -e '.error.code=="instance_conflict"' "$tmpdir/failure" >/dev/null
printf 'KNS MiChongs OK\n'