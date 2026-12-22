#!/usr/bin/env bash
set -eo pipefail
cd "$(dirname "$0")/.."
source ./install.sh
NON_INTERACTIVE=1
CLI_SNI=''
onebox_safe_sni_jobs() { return 1; }
resolve_reality_sni KNS_SNI
[[ $KNS_SNI == www.viewsonic.com ]]
resolve_reality_sni plain
[[ $plain == www.sinet.ad.jp ]]
onebox_safe_sni_jobs() { return 0; }
run_reality_sni_selection() { return 1; }
resolve_reality_sni KNS_SNI
[[ $KNS_SNI == www.viewsonic.com ]]
run_reality_sni_selection() { echo selected.example.org; }
resolve_reality_sni KNS_SNI
[[ $KNS_SNI == selected.example.org ]]
