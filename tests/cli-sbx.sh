#!/usr/bin/env bash
set -Eeo pipefail
trap 'printf "failure at line %s\n" "$LINENO" >&2' ERR
cd "$(dirname "$0")/.."
MI_BIN=$(command -v "${1:-${MI_BIN:-sing-box}}")
source ./install.sh
/usr/local/lib/onebox/sing-box() { "$MI_BIN" "$@"; }
umask 077
tmpdir=$(mktemp -d)
trap 'rm -rf -- "$tmpdir"' EXIT
CONFIG_DIR=$tmpdir CONFIG_FILE=$tmpdir/config.json SECRETS_FILE=$tmpdir/.secrets
XRAY_CONFIG_FILE=$tmpdir/xray.json HOPPING_FILE=$tmpdir/hop CERT_DIR=$tmpdir
printf '%s\n' '{"inbounds":[]}' > "$CONFIG_FILE"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 \
    -subj /CN=test.example.org -addext subjectAltName=DNS:test.example.org \
    -keyout "$tmpdir/self.key" -out "$tmpdir/self.cer" 2>/dev/null
cp "$tmpdir/self.key" "$tmpdir/real.key"
cp "$tmpdir/self.cer" "$tmpdir/real.cer"
ss() { :; }
init_base() { :; }
fetch_script() { :; }
ensure_deps() { :; }
backup_config() { :; }
commit_config() { :; }
print_config_detail() { :; }
close_fw_port() { printf '%s %s\n' "$1" "$2" >> "$tmpdir/closed"; }
remove_fw_record() { :; }
restart_service() { "$MI_BIN" check -c "$CONFIG_FILE"; }
cli() { parse_cli "$@"; cli_dispatch; }
change() { cli "$@" >"$tmpdir/out" 2>"$tmpdir/err" || { printf 'failed: %s %s\n' "$1" "$3" >&2; return 1; }; }
conf() { jq -e "$@" "$CONFIG_FILE" >/dev/null; }
uuid=$("$MI_BIN" generate uuid)
change add --protocol xhttp-h3 --tag solo --port 28441 --uuid "$uuid" --cert self --sni test.example.org --firewall skip
conf --arg u "$uuid" '.inbounds[0] | .users==[{uuid:$u}] and .tls.alpn==["h3"] and .transport.type=="xhttp"'
check_port_in_config 28441 udp
if check_port_in_config 28441 tcp; then exit 1; fi
link=$(cli links --tag solo --address ::1)
[[ $link == "vless://$uuid@[::1]:28441?"*security=tls*alpn=h3*type=xhttp*path=* ]]
change add --protocol xhttp-h3 --tag quic --port 28442 --cert self --enc random --enc-auth mlkem768 --padding 20-60 --flow xtls-rprx-vision-udp443 --firewall skip
change add --protocol xhttp-reality --tag tcp --port 28442 --sni www.sinet.ad.jp --enc xorpub --padding 80 --flow xtls-rprx-vision-udp443 --firewall skip
conf '[.inbounds[]|select(.listen_port==28442)]|length==2 and all(.users[0].flow=="xtls-rprx-vision")'
for proto in xhttp-h3 xhttp-reality; do
    if (cli add --protocol "$proto" --tag duplicate --port 28442 --sni www.sinet.ad.jp --firewall skip) >/dev/null 2>&1; then exit 1; fi
done
url() { cli links --tag "$1" --address ::1; }
h3=$(url quic)
tcp=$(url tcp)
[[ $h3 == *encryption=mlkem768x25519plus.random.*'&flow=xtls-rprx-vision-udp443&'*extra=*20-60* ]]
[[ $tcp == *encryption=mlkem768x25519plus.xorpub.*'&flow=xtls-rprx-vision-udp443&'*extra=*80* ]]
change edit --tag quic --port 28443 --firewall skip
[[ $(url quic) == "${h3/28442/28443}" && $(url tcp) == "$tcp" ]]
change edit --tag tcp --port 28443 --firewall skip
change delete --tag quic --yes
[[ $(url tcp) == "${tcp/28442/28443}" ]]
change delete --tag tcp --yes
change add --protocol xhttp-reality --tag plain --port 28442 --sni www.sinet.ad.jp --flow none --padding off --enc none --firewall skip
plain=$(url plain)
[[ $plain == *encryption=none* && $plain != *flow=* && $plain != *extra=* ]]
change add --protocol xhttp-h3 --tag vision --port 28442 --cert self --flow xtls-rprx-vision --enc native --padding 32 --firewall skip
vision=$(url vision)
[[ $vision == *encryption=mlkem768x25519plus.native.*'&flow=xtls-rprx-vision&'*extra=*32* ]]
change delete --tag plain --yes
[[ $(url vision) == "$vision" ]]
change delete --tag vision --yes
if grep -qE '_2844[23]=' "$SECRETS_FILE"; then exit 1; fi
if (parse_cli add --protocol xhttp-h23) >/dev/null 2>&1; then exit 1; fi
legacy_pair() {
    local nodes
    nodes=$(xhttp_tls_inbounds "$1" :: "$2" "$uuid" xhttp-h23 "$tmpdir/$3.cer" "$tmpdir/$3.key" auto '')
    jq --argjson nodes "$nodes" '.inbounds += $nodes' "$CONFIG_FILE" > "$tmpdir/new"
    mv "$tmpdir/new" "$CONFIG_FILE"
    restart_service
}
legacy_pair pair 28442 real
conf '[.inbounds[]|select(.listen_port==28442)]|length==2 and .[0].users==.[1].users and .[0].transport==.[1].transport and (map(.tls.alpn[0])|sort)==["h2","h3"]'
for net in tcp udp; do check_port_in_config 28442 "$net"; done
links=$(cli links --tag pair)
[[ $links == *'@test.example.org:28442?'*alpn=h2*insecure=0*$'\n'*alpn=h3* ]]
[[ $(cli list | wc -l) == 2 ]]
edit() { local node; node=$(menu_node_snapshot "$1"); NON_INTERACTIVE=0 modify_config "$1" "$node" "$2" <<< "$3" >"$tmpdir/out" 2>"$tmpdir/err" || { printf "failed edit %s\n" "$2" >&2; return 1; }; }
edit pair uuid "$uuid"
edit pair tag renamed
edit renamed port $'28443\nn'
edit renamed cert 2
conf --arg u "$uuid" '[.inbounds[]|select(.listen_port==28443 and .users[0].uuid==$u and (.tls.certificate_path|endswith("self.cer")))]|length==2'
change delete --tag renamed --yes
conf '.inbounds|length==1'
grep -qx '28443 both' "$tmpdir/closed"
echo xhttp-ok
printf 'a:@/#%s\n' "$(openssl rand -hex 12)" > "$tmpdir/pass"
change add --protocol socks5 --tag proxy --port 28441 --password-file "$tmpdir/pass" --firewall skip
conf --rawfile pass "$tmpdir/pass" '.inbounds[1] | .type=="socks" and .users==[{username:"proxy",password:($pass|rtrimstr("\n"))}]'
link=$(cli links --tag proxy --address 127.0.0.1)
[[ $link == socks5://proxy:a%3A%40%2F%23*@127.0.0.1:28441* ]]
edit proxy tag user2
edit user2 pass ''
conf '.inbounds[1].users[0] | .username=="user2" and (.password|length)>0'
change delete --tag user2 --yes
grep -qx '28441 tcp' "$tmpdir/closed"
echo socks-ok
change add --protocol anytls-reality --tag ar --port 28441 --sni www.sinet.ad.jp --password-file "$tmpdir/pass" --firewall skip
link=$(cli links --tag ar --address ::1)
[[ $link == anytls://a%3A%40%2F%23*'@[::1]:28441?security=reality&sni=www.sinet.ad.jp&fp=chrome&pbk='*'&sid='* ]]
if change add --protocol xhttp-h3 --tag dupe --port 28441 --firewall skip 2>/dev/null; then exit 1; fi
change delete --tag solo --yes
grep -qx '28441 udp' "$tmpdir/closed"
edit ar port $'28444\nn'
edit ar pass ''
link=$(cli links --tag ar --address ::1)
[[ $link == *':28444?security=reality'*'&pbk='* ]]
change delete --tag ar --yes
if grep -q 'REALITY_PUB_2844' "$SECRETS_FILE"; then exit 1; fi
conf '.inbounds|length==0'
echo anytls-reality-ok
legacy_pair dual 28445 self
change edit --tag dual --new-tag updated
change edit --tag updated --port 28446 --firewall skip
change edit --tag updated --uuid "$uuid"
conf --arg u "$uuid" 'length>0 and (.inbounds | length==2 and all(.listen_port==28446 and .users[0].uuid==$u))'
change add --protocol socks5 --tag login --port 28447 --firewall skip
if (cli edit --tag login --port 28446 --firewall skip) > /dev/null 2>&1; then exit 1; fi
change edit --tag login --password-file "$tmpdir/pass"
change add --protocol anytls-reality --tag ar --sni www.sinet.ad.jp --port 28448 --firewall skip
change edit --tag ar --sni www.apache.org
conf '.inbounds[-1].tls.reality.handshake.server=="www.apache.org"'
echo edit-ok
for protocol in socks5 anytls-reality; do
    if (parse_cli add --protocol "$protocol" --cert self) >/dev/null 2>&1; then echo rejected-options-failed; exit 1; fi
done
if (parse_cli add --protocol xhttp-h3 --flow bad) >/dev/null 2>&1; then exit 1; fi
if (parse_cli add --protocol xhttp-h3 --enc none --enc-auth x25519) >/dev/null 2>&1; then exit 1; fi
if (parse_cli add --protocol xhttp-h3 --password-file "$tmpdir/pass") >/dev/null 2>&1; then exit 1; fi
if (parse_cli add --protocol socks5 --uuid "$uuid") >/dev/null 2>&1; then exit 1; fi
if (parse_cli add --protocol socks5 --sni test.example.org) >/dev/null 2>&1; then exit 1; fi
if (parse_cli add --protocol anytls-reality --sni apple.com) >/dev/null 2>&1; then exit 1; fi
[[ $(kns_config_transport_references 28446 udp) == 1 && $(kns_config_transport_references 28446 tcp) == 1 ]]
echo options-ok
ui_clear() { :; }
pause() { :; }
menu_action() { [[ $1 == add ]] && printf '%s\n' "$2" >> "$tmpdir/menu"; }
NON_INTERACTIVE=0 menu_add_node <<< $'8\n9\n10\n11\n0' >/dev/null
[[ $(<"$tmpdir/menu") == $'8\n10\n11' ]]
NON_INTERACTIVE=0 xhttp_menu_options 8 <<< $'\n\n\n\n\n' >/dev/null
[[ $CLI_FLOW == none && $CLI_PADDING == off && $CLI_ENC_MODE == none ]]
echo menu-ok
