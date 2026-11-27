#!/bin/bash
# shellcheck disable=SC2015,SC2016
# Plain-bash test runner: feeds recorded command output to the plugin via VPNGLANCE_FIXTURES.
cd "$(dirname "$0")/.." || exit 1
PLUGIN=./vpnglance.15s.sh
BASH_BIN=${BASH_BIN:-/bin/bash}
pass=0; fail=0; current=""

out() { VPNGLANCE_FIXTURES="tests/fixtures/$1" VPNGLANCE_CONFIG=/nonexistent "$BASH_BIN" "$PLUGIN" "${@:2}"; }
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); printf 'FAIL %s: %s\n' "$current" "$1"; }
has() { case $1 in *"$2"*) ok ;; *) bad "expected to contain: $2"; printf '%s\n' "$1" | sed 's/^/    | /' | head -40 ;; esac; }
lacks() { case $1 in *"$2"*) bad "should not contain: $2" ;; *) ok ;; esac; }

# case STATE-TITLE SFIMAGE VERDICT-SNIPPET [more dropdown snippets...]
check() {
  current=$1; local fx=$1 word=$2 icon=$3 bar rep js
  shift 3
  bar=$(out "$fx"); rep=$(out "$fx" --report --no-color); js=$(out "$fx" --json)
  [ "$(head -1 <<<"$bar" | sed 's/ |.*//')" = "$word" ] || bad "title '$(head -1 <<<"$bar")' != $word"
  has "$(head -1 <<<"$bar")" "sfimage=$icon"
  python3 -c 'import json,sys; json.load(sys.stdin)' <<<"$js" 2>/dev/null && ok || bad "invalid JSON: $js"
  local s; for s in "$@"; do has "$bar"$'\n'"$rep" "$s"; done
}

check direct              Direct        shield                      "Direct: no VPN" "IPv4  198.51.100.23" "System proxy off"
check offline             Offline       wifi.slash                  "Offline: no network route"
check mesh-tailscale      Direct        shield                      "Tailscale mesh is up" "mesh only"
check split-globalprotect Split         shield.lefthalf.filled      "Split tunnel: GlobalProtect (Work VPN)" "utun6  10.20.30.40" "Open GlobalProtect"
check proxy-v2rayn        Proxy         arrow.triangle.branch       "System proxy on (v2rayN)" "HTTP   127.0.0.1:10808  · v2rayN" "Running: v2rayN, Xray"
check pac-proxy           Proxy         arrow.triangle.branch       "PAC http://wpad.example.com/proxy.pac"
check pac-split           Split         shield.lefthalf.filled      "a PAC file sends some sites"
check vpn-wireguard       VPN           lock.shield.fill            "Full VPN via WireGuard (Home server)" "IPv4  203.0.113.10  · Home server" "IPv6  2001:db8:ffff::10  · Home server v6" "Backup  · AmneziaWG" "Open WireGuard"
check vpn-tailscale-exit  VPN           lock.shield.fill            "Tailscale (exit node)" "AS64501 Example Fiber"
check vpn-warp            VPN           lock.shield.fill            "Full VPN via Cloudflare WARP" "AS13335 Cloudflare, Inc."
check vpn-globalprotect   VPN           lock.shield.fill            "Full VPN via GlobalProtect, likely"
check vpn-mesh-sidecar    VPN           lock.shield.fill            "Full VPN via WireGuard (Home server)" "mesh only"
check leak-v6-route       "VPN·v6 leak" exclamationmark.shield.fill "IPv6 is routed outside the tunnel (via en0)"
check leak-v6-asn         "VPN·v6 leak" exclamationmark.shield.fill "IPv6 exits via Example Broadband, IPv4 via Example Cloud GmbH"
check leak-home-asn       "VPN·leak"    exclamationmark.shield.fill "IPv4 exits via your home ISP (AS64500)"
check dns-outside         VPN           lock.shield.fill            "DNS may bypass the tunnel: resolver 192.168.1.1 is on en0 (heuristic)"
check lookup-off          Direct        shield                      "Lookups disabled" "lookups disabled (PUBLIC_IP_LOOKUP=0)"
check extras-hint         Split         shield.lefthalf.filled      "only example.com is tunneled" "item one | sfimage=star"

current="leak-home-asn source"; has "$(out leak-home-asn --report --no-color)" "VPN via OpenVPN"
current="extras-not-in-direct-output"; lacks "$(out direct)" "VPNGLANCE_STATE"
current="extras strip params in report"; r=$(out extras-hint --report --no-color); has "$r" "item one"; lacks "$r" "sfimage=star"
current="flag emoji"; has "$(out vpn-warp)" "🇳🇱 IPv4"
current="copy action"; has "$(out direct)" "param1=--copy param2=198.51.100.23"
current="icon-only title"; t=$(VPNGLANCE_FIXTURES=tests/fixtures/direct "$BASH_BIN" "$PLUGIN" | head -1)
d=$(mktemp -d); cp -R tests/fixtures/vpn-warp/. "$d"; echo 'TITLE_STYLE=icon' >"$d/config"
t=$(VPNGLANCE_FIXTURES=$d "$BASH_BIN" "$PLUGIN" | head -1); rm -rf "$d"
[ "${t%% |*}" = "" ] && ok || bad "icon-only title not empty: $t"

for s in vpn leak proxy split mesh direct offline; do
  current="demo $s"
  "$BASH_BIN" "$PLUGIN" --demo "$s" >/dev/null && ok || bad "demo failed"
  "$BASH_BIN" "$PLUGIN" --demo "$s" --json | python3 -c 'import json,sys; json.load(sys.stdin)' && ok || bad "demo json"
done
current="unknown option"; "$BASH_BIN" "$PLUGIN" --bogus >/dev/null 2>&1; [ $? = 2 ] && ok || bad "exit code"

echo "$pass passed, $fail failed ($("$BASH_BIN" -c 'echo $BASH_VERSION'))"
[ $fail = 0 ]
