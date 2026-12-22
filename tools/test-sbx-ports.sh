#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
d=$(mktemp -d)
trap 'rm -rf -- "$d"' EXIT
mkdir "$d/old"
cd_old=$PWD/sbx-ports.sh
cd "$d/old"
printf '%s\n' do-not-show >sb.json
files=(port_vl_re port_xh port_xu port_xc port_an port_ar port_hy2 port_so)
keys=(vlpt xhpt xupt xcpt anpt arpt hypt sopt)
protocols=(reality xhttp-reality xhttp-h3 xhttp-h23 anytls anytls-reality hysteria2 socks5)
for i in "${!files[@]}"; do
    printf '%s\n' "$((20000+i))" >"${files[i]}"
    printf '%s %s %s\n' "${keys[i]}" "${protocols[i]}" "$((20000+i))" >>../expected
done
cp -r . ../before
bash "$cd_old" . >../actual
diff -q ../expected ../actual
diff -qr ../before .
mkdir container
printf '443\n' >container/vlpt
[[ $(bash "$cd_old" container) == 'vlpt reality 443' ]]
printf '444\n' >container/xupt
printf '445\n' >container/xcpt
[[ $(bash "$cd_old" container) == $'vlpt reality 443\nxupt xhttp-h3 444\nxcpt xhttp-h23 445' ]]
rm container/xupt container/xcpt
reject() {
    if bash "$cd_old" container >../out 2>&1; then exit 1; fi
    ! grep -q do-not-show ../out || exit 1
}
for bad in 0 65536 do-not-show $'443\ndo-not-show'; do
    printf '%s\n' "$bad" >container/vlpt
    reject
done
rm container/vlpt
reject
ln -s ../port_xh container/vlpt
reject
printf 'sbx-ports-ok\n'
