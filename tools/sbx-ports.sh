#!/usr/bin/env bash
# Read only known port markers, never sb.json, exports or shell history.
set +x
set -eu
export LC_ALL=C
[[ $# == 1 && -d $1 && -r $1 && -x $1 ]] || { echo '用法: bash sbx-ports.sh /path/to/agsbx' >&2; exit 2; }
rows=()
inspect() {
    local key=$1 proto=$2 file port
    shift 2
    for file in "$@"; do
        [[ -e $file || -L $file ]] || continue
        if [[ -L $file || ! -f $file || ! -r $file ]] ||
           IFS= read -r -d '' -n 7 port <"$file" ||
           [[ ! ${port%$'\n'} =~ ^[1-9][0-9]{0,4}$ ]] || (( ${port%$'\n'} > 65535 )); then
            echo "$key 端口记录异常，请在本机核对。" >&2
            exit 1
        fi
        rows+=("$key $proto ${port%$'\n'}")
    done
}
inspect vlpt reality "$1/port_vl_re" "$1/vlpt"
inspect xhpt xhttp-reality "$1/port_xh" "$1/xhpt"
inspect xupt xhttp-h3 "$1/port_xu" "$1/xupt"
inspect xcpt xhttp-h23 "$1/port_xc" "$1/xcpt"
inspect anpt anytls "$1/port_an" "$1/anpt"
inspect arpt anytls-reality "$1/port_ar" "$1/arpt"
inspect hypt hysteria2 "$1/port_hy2" "$1/hypt"
inspect sopt socks5 "$1/port_so" "$1/sopt"
(( ${#rows[@]} )) || { echo '未找到已知端口记录。' >&2; exit 1; }
printf '%s\n' "${rows[@]}"
