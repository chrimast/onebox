#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
MI_BIN=$(command -v "${1:-${MI_BIN:-sing-box}}")
source ./install.sh
/usr/local/lib/onebox/sing-box() { "$MI_BIN" "$@"; }
tmpdir=$(mktemp -d)
trap 'rm -rf -- "$tmpdir"' EXIT
CONFIG_DIR=$tmpdir CONFIG_FILE=$tmpdir/config.json SECRETS_FILE=$tmpdir/.secrets
XRAY_CONFIG_FILE=$tmpdir/xray.json HOPPING_FILE=$tmpdir/hop
printf '%s\n' '{"inbounds":[]}' > "$CONFIG_FILE"
check_port() { return 1; }
warn_port_shared() { :; }
backup_config() { :; }
commit_config() { :; }
print_config_detail() { :; }
check_kernel_config() { "$MI_BIN" check -c "$1"; }
restart_service() { check_kernel_config "$CONFIG_FILE"; }
parse_cli add --non-interactive --protocol xhttp-reality --port 24455 --tag demo --sni www.sinet.ad.jp --firewall skip --xhttp-path /test --enc-auth mlkem768
init_base() { :; }
fetch_script() { :; }
cli_dispatch
jq -e '.inbounds[0] | .transport.type=="xhttp" and .transport.path=="/test" and .tls.server_name=="www.sinet.ad.jp" and (.decryption|startswith("mlkem768x25519plus.native."))' "$CONFIG_FILE" >/dev/null
link=$(build_share_url demo 127.0.0.1)
[[ $link == *'encryption=mlkem768x25519plus.native.'*'type=xhttp'*'mode=auto'*'extra='* ]]
[[ ! -f $XRAY_CONFIG_FILE ]]
echo cli-mi-ok
