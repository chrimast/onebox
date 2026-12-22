#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Load only kernel functions; redirect every installed path into the sandbox.
source <(awk '/^(get_latest_version|kernel_[a-z_]+|download_kernel_archive|install_kernel|install_kernel_binary|check_kernel_config|require_kernel_binary|sb_bin_ge_112|kns_current_kernel_version|kns_update_kernel|fetch_url|http_get)\(\) \{/{emit=1} emit{print} /^}/{emit=0}' install.sh | sed 's|/usr/local/lib/onebox|$tmp/lib|g')
CONFIG_DIR=$tmp CONFIG_FILE=$tmp/config.json SB_ARCH=amd64 PACKAGE_MANAGER=apt-get GLOBAL_LATEST_VER=''
mkdir "$tmp/lib"
run_step() { shift; "$@"; }
managed_service_state() { echo inactive; }
stop_sing_box_if_present() { :; }
restart_service() { touch "$tmp/restart"; return 1; }
chown() { :; }
upgrade_config_schema() { echo '{"log":{"level":"warn"}}' > "$1"; }
echo '{}' > "$CONFIG_FILE"
printf '#!/bin/sh\necho "sing-box version 1.12.0"\n' > "$tmp/lib/sing-box"
chmod +x "$tmp/lib/sing-box"
[[ $(kns_current_kernel_version) == 1.12.0 ]]
printf '%s\n1.12.0\n' "$(date +%s)" > "$tmp/.version_cache"
if [[ ${1:-} == --live ]]; then
    version=$(get_latest_version)
    [[ -n $version && $version != 1.12.0 ]]
    install_kernel "$version" preserve
    check_kernel_config "$CONFIG_FILE"
    echo "live check OK: $(kns_current_kernel_version)"
    exit 0
fi
fixture=1.15.0-beta.4-xiaobaf14g.3
stem=sing-box-$fixture-linux-amd64
url=https://github.com/MiChongs/sing-box/releases/download/v$fixture/$stem.tar.gz
printf '#!/bin/sh\ncase $1 in version) echo "sing-box version %s";; check) exit 0;; esac\n' "$fixture" > "$tmp/$stem"
tar czf "$tmp/pkg" -C "$tmp" "$stem"
sum=$(sha256sum "$tmp/pkg")
http_get() {
    local release
    release=$(jq -cn --arg tag "v$fixture" --arg url "$url" --arg digest "${digest}" '{tag_name:$tag,prerelease:true,assets:[{name:($url|split("/")|last),browser_download_url:$url,digest:$digest}]}')
    case $1 in
        'https://api.github.com/repos/MiChongs/sing-box/releases?per_page=5') printf '[{"tag_name":"v2.0.0","assets":[]},%s]\n' "$release" ;;
        "https://api.github.com/repos/MiChongs/sing-box/releases/tags/v$fixture") echo "$release" ;;
        *) return 1 ;;
    esac
}
fetch_url() { [[ $1 == "$url" ]] && cp "$tmp/pkg" "$2"; }
digest=sha256:${sum%% *}
[[ $(get_latest_version) == "$fixture" ]] || { echo 'wrong release or stale cache'; exit 1; }
for bad in '' "sha256:$(printf '%064d' 0)"; do
    if digest=$bad download_kernel_archive "$fixture" "$tmp"; then exit 1; fi
done
if install_kernel "$fixture" restart; then exit 1; fi
[[ -f $tmp/restart && $(kns_current_kernel_version) == 1.12.0 && $(<"$CONFIG_FILE") == '{}' ]]
KNS_REQUEST_FILE=$tmp/request
printf '{"upgrade":{"version":"latest"}}' > "$KNS_REQUEST_FILE"
kns_callback() { :; }
kns_emit_error() { printf '%s\n' "$*" >&2; }
kns_update_kernel
[[ $(kns_current_kernel_version) == "$fixture" ]]
jq -e --arg v "$fixture" '.previousVersion=="1.12.0" and .singBoxVersion==$v and .serviceState=="inactive"' <<< "$KNS_OPERATION_RESULT"
echo 'kernel tests OK'
