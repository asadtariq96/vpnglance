#!/bin/bash
# <xbar.title>vpnglance</xbar.title>
# <xbar.version>v0.1.0</xbar.version>
# <xbar.desc>See at a glance whether your Mac is on a full VPN, a split tunnel, a system proxy or direct, and catch IPv6 leaks.</xbar.desc>
# <xbar.dependencies>bash,curl</xbar.dependencies>
# <swiftbar.hideAbout>true</swiftbar.hideAbout>
# <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>
#
# vpnglance: SwiftBar plugin and CLI. Run `vpnglance.15s.sh --help` for usage.

VERSION="0.1.0"

export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
# Lookups must see the real route, not a shell proxy.
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
CONFIG="${VPNGLANCE_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/vpnglance/config}"
EXTRAS_DIR="${VPNGLANCE_EXTRAS_DIR:-$(dirname "$CONFIG")/extras.d}"
CACHE_DIR="${VPNGLANCE_CACHE_DIR:-$HOME/Library/Caches/vpnglance}"
FIX="${VPNGLANCE_FIXTURES:-}"

# ---------- defaults (override in the config file) ----------
PUBLIC_IP_LOOKUP=1
IP_PROVIDER=ipinfo
CACHE_TTL=60
TITLE_STYLE=text
HOME_ASN=""
KNOWN_EXITS=""
SPLIT_PAC_URLS=""
DNS_CHECK=1
EXTRAS=1

usage() {
  cat <<'EOF'
vpnglance: is this Mac on a VPN, a split tunnel, a proxy, or direct?

Usage:
  vpnglance                  SwiftBar menu output
  vpnglance --report         plain-text report (always does a fresh lookup)
  vpnglance --json           machine-readable state
  vpnglance --demo STATE     fake data: vpn, leak, proxy, split, mesh, direct, offline
  vpnglance --learn-home     record your ISP's ASN as HOME_ASN (run with the VPN off)
  vpnglance --refresh        ignore the exit-IP cache for this run
  vpnglance --clear-cache    drop the exit-IP cache
  vpnglance --version

Config: ~/.config/vpnglance/config   Extras: ~/.config/vpnglance/extras.d/*.sh
EOF
}

MODE=bar; DEMO="${VPNGLANCE_DEMO:-}"; FORCE=0; LEARN=0
while [ $# -gt 0 ]; do
  case $1 in
    --report) MODE=report ;;
    --json) MODE=json ;;
    --demo) DEMO="${2:-}"; shift ;;
    --refresh) FORCE=1 ;;
    --clear-cache) rm -f "$CACHE_DIR/exit"; exit 0 ;;
    --learn-home) LEARN=1; MODE=report ;;
    --copy) printf '%s' "${2:-}" | pbcopy; exit 0 ;;
    --copy-report) "$SELF" --report --no-color | pbcopy; exit 0 ;;
    --no-color) NO_COLOR=1 ;;
    --version) echo "vpnglance $VERSION"; exit 0 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "vpnglance: unknown option $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

if [ -n "$FIX" ]; then
  # shellcheck disable=SC1091
  [ -f "$FIX/config" ] && . "$FIX/config"
  EXTRAS_DIR="$FIX/extras.d"
elif [ -z "$DEMO" ] && [ -f "$CONFIG" ]; then
  # shellcheck disable=SC1090
  . "$CONFIG"
fi

# run FIXTURE-NAME CMD...: real command output, or the recorded fixture in test mode.
run() {
  local f=$1; shift
  if [ -n "$FIX" ]; then [ -f "$FIX/$f" ] && cat "$FIX/$f"; return 0; fi
  "$@" 2>/dev/null
}

is_tun() { case $1 in utun*|ipsec*|ppp*|tun*|tap*) return 0 ;; esac; return 1; }
is_cgnat() { local a=${1#100.}; [ "$a" != "$1" ] && a=${a%%.*} && [ "$a" -ge 64 ] && [ "$a" -le 127 ]; }

# id;Display name;kind;scutil type regex;process regex;app name
# kind: vpn = consumer/self-hosted VPN, corp = company VPN, mesh = overlay network, proxy = proxy client
VENDORS='singbox;sing-box;proxy;nekohasekai|sing-box;/sing-box( |$)|/SFM\.app/;
clash;Clash;proxy;clash;/Clash Verge\.app/|/verge-mihomo|/mihomo( |$)|/clash( |$);Clash Verge
hiddify;Hiddify;proxy;hiddify;/Hiddify\.app/|HiddifyCli;Hiddify
tun2socks;tun2socks;proxy;-;/tun2socks( |$);
openvpn;OpenVPN;vpn;net\.openvpn;/openvpn( |$)|/OpenVPN Connect\.app/;OpenVPN Connect
tunnelblick;Tunnelblick;vpn;tunnelblick;/Tunnelblick\.app/;Tunnelblick
wireguard;WireGuard;vpn;com\.wireguard;/wireguard-go( |$)|/WireGuard\.app/Contents/MacOS/;WireGuard
amneziawg;AmneziaWG;vpn;amnezia;/amneziawg-go( |$)|/AmneziaWG\.app/|/AmneziaVPN\.app/;AmneziaWG
mullvad;Mullvad VPN;vpn;net\.mullvad;/mullvad-daemon( |$)|/Mullvad VPN\.app/;Mullvad VPN
protonvpn;Proton VPN;vpn;ch\.proton;/Proton ?VPN\.app/;Proton VPN
nordvpn;NordVPN;vpn;nordvpn;/NordVPN[^/]*\.app/;NordVPN
surfshark;Surfshark;vpn;surfshark;/Surfshark\.app/;Surfshark
expressvpn;ExpressVPN;vpn;expressvpn;/ExpressVPN\.app/|/expressvpnd( |$);ExpressVPN
warp;Cloudflare WARP;vpn;com\.cloudflare;/Cloudflare WARP\.app/|/CloudflareWARP( |$);Cloudflare WARP
globalprotect;GlobalProtect;corp;paloaltonetworks;/PanGPS( |$)|/GlobalProtect\.app/;GlobalProtect
cisco;Cisco Secure Client;corp;com\.cisco;/vpnagentd( |$)|/Cisco Secure Client\.app/|/Cisco AnyConnect;Cisco Secure Client
tailscale;Tailscale;mesh;tailscale;/Tailscale\.app/|/tailscaled( |$);Tailscale
netbird;NetBird;mesh;netbird;/netbird (service run|up)|/NetBird\.app/;NetBird
zerotier;ZeroTier;mesh;zerotier;/zerotier-one( |$);ZeroTier
v2rayn;v2rayN;proxy;v2rayn;/v2rayN\.app/;v2rayN
xray;Xray;proxy;-;/xray( |$);
hysteria;Hysteria;proxy;-;/hysteria( |$);'

port_name() {
  case $1 in
    10808|10809) echo "v2rayN" ;;
    7890|7891|7897) echo "Clash" ;;
    12334) echo "Hiddify" ;;
    2080) echo "sing-box" ;;
    6152|6153) echo "Surge" ;;
    9050|9150) echo "Tor" ;;
    8118) echo "Privoxy" ;;
    1080) echo "SOCKS" ;;
  esac
}

# Regional-indicator flag from a 2-letter country code, built from raw UTF-8 bytes (bash 3.2 has no \U).
flag() {
  local cc=$1 out="" i c n
  case $cc in [A-Z][A-Z]) ;; *) return ;; esac
  for i in 0 1; do
    c=${cc:$i:1}; n=$(( $(printf '%d' "'$c") - 65 + 166 ))
    out="$out\\0360\\0237\\0207\\0$(printf '%03o' "$n")"
  done
  printf '%b' "$out"
}

# ---------- collect ----------
collect() {
  def4=$(run route4 route -n get default | awk '/interface:/{print $2; exit}')
  def6=$(run route6 route -n get -inet6 default | awk '/interface:/{print $2; exit}')

  # name up ipv4 has-v6 (non link-local), one line per interface
  ifaces=$(run ifconfig ifconfig | awk '
    /^[a-z0-9]+: flags=/ { if (n) print n, up, v4, v6; n=$1; sub(/:$/,"",n); up=(index($2,"<UP")>0)?1:0; v4="-"; v6=0; next }
    $1=="inet" && v4=="-" { v4=$2 }
    $1=="inet6" && $2 !~ /^fe80/ && $2 != "::1" { v6=1 }
    END { if (n) print n, up, v4, v6 }')

  tunnels=(); tunnels_down=()
  local name up v4a v6a
  while read -r name up v4a v6a; do
    [ -z "$name" ] && continue
    case $name in utun*|ipsec*|ppp*|tun*|tap*|feth*|zt*) ;; *) continue ;; esac
    [ "$v4a" = "-" ] && [ "$v6a" = 0 ] && continue
    if [ "$up" = 1 ]; then tunnels+=("$name $v4a $v6a"); else tunnels_down+=("$name $v4a"); fi
  done <<<"$ifaces"

  local ps_out ncl
  ncl=$(run nc_list scutil --nc list)
  ps_out=$(run ps ps -axo args=)
  ident=$(awk -F';' '
    FNR==1 { f++ }
    f==1 { if (NF<6) next; n++; id[n]=$1; nm[n]=$2; kd[n]=$3; ncre[n]=$4; pre[n]=$5; app[n]=$6; next }
    f==2 {
      if (!match($0, /\([A-Za-z]+\)/)) next
      st=substr($0, RSTART+1, RLENGTH-2)
      cn=$0; if (!sub(/^[^"]*"/,"",cn)) next; sub(/".*/,"",cn)
      t=$0; sub(/.*\[/,"",t); sub(/\].*/,"",t); sub(/^VPN:/,"",t)
      lt=tolower(t); hit=0
      for (k=1;k<=n;k++) if (ncre[k]!="-" && lt ~ ncre[k]) { hit=k; break }
      if (hit) print "NC;" st ";" cn ";" t ";" id[hit] ";" nm[hit] ";" kd[hit] ";" app[hit]
      else if (t ~ /^(IPSec|IKEv2)/) print "NC;" st ";" cn ";" t ";ipsec;IKEv2/IPsec;vpn;"
      else if (t ~ /^PPP/) print "NC;" st ";" cn ";" t ";ppp;L2TP/PPP;vpn;"
      else print "NC;" st ";" cn ";" t ";other;" cn ";vpn;"
      next
    }
    f==3 { for (k=1;k<=n;k++) if (!found[k] && pre[k]!="-" && $0 ~ pre[k]) found[k]=1 }
    END { for (k=1;k<=n;k++) if (found[k]) print "PROC;" id[k] ";" nm[k] ";" kd[k] ";" app[k] }
  ' <(printf '%s\n' "$VENDORS") <(printf '%s\n' "$ncl") <(printf '%s\n' "$ps_out"))

  px=$(run proxy scutil --proxy)
  pget() { awk -v k="$1" '$1==k{print $3; exit}' <<<"$px"; }
  pac_on=$(pget ProxyAutoConfigEnable); pac_url=$(pget ProxyAutoConfigURLString)
  http_on=$(pget HTTPEnable);   http_hp=$(pget HTTPProxy);  http_hp=${http_hp:+$http_hp:$(pget HTTPPort)}
  https_on=$(pget HTTPSEnable); https_hp=$(pget HTTPSProxy); https_hp=${https_hp:+$https_hp:$(pget HTTPSPort)}
  socks_on=$(pget SOCKSEnable); socks_hp=$(pget SOCKSProxy); socks_hp=${socks_hp:+$socks_hp:$(pget SOCKSPort)}

  dns_ns=""; dns_if=""
  if [ "$DNS_CHECK" = 1 ]; then
    read -r dns_if dns_ns <<<"$(run dns scutil --dns | awk '
      /^resolver #/ { if (seen) exit; seen=1; next }
      /^$/ && seen && (ns!="") { exit }
      /nameserver\[/ { ns = ns (ns==""?"":",") $3 }
      /if_index/ { gsub(/[()]/,"",$4); ifn=$4 }
      END { print (ifn==""?"-":ifn), ns }')"
  fi
}

demo_data() {
  def4=en0; def6=en0; tunnels=(); tunnels_down=(); ident=""
  ifaces="en0 1 192.168.1.20 1"
  pac_on=0; pac_url=""; http_on=0; http_hp=""; https_on=0; https_hp=""; socks_on=0; socks_hp=""
  dns_if=en0; dns_ns=192.168.1.1
  v4="198.51.100.23|AS64500|Example Broadband|GB"; v6="2001:db8:1234::23|AS64500|Example Broadband|GB"
  case $DEMO in
    vpn|fullvpn|leak)
      def4=utun5; def6=utun5; tunnels=("utun5 10.64.0.2 1"); dns_if=utun5; dns_ns=10.64.0.1
      ident="NC;Connected;Home server;com.wireguard.macos;wireguard;WireGuard;vpn;WireGuard
PROC;wireguard;WireGuard;vpn;WireGuard"
      v4="203.0.113.10|AS64510|Example Cloud GmbH|DE"; v6="2001:db8:ffff::10|AS64510|Example Cloud GmbH|DE"
      KNOWN_EXITS="Home server=203.0.113.10,Home server=2001:db8:ffff:*"
      if [ "$DEMO" = leak ]; then def6=en0; v6="2001:db8:1234::23|AS64500|Example Broadband|GB"; fi ;;
    proxy)
      http_on=1; http_hp="127.0.0.1:7890"; https_on=1; https_hp="127.0.0.1:7890"; socks_on=1; socks_hp="127.0.0.1:7890"
      ident="PROC;clash;Clash;proxy;Clash Verge" ;;
    split)
      tunnels=("utun4 10.20.30.40 0")
      ident="NC;Connected;Work VPN;com.paloaltonetworks.GlobalProtect.client;globalprotect;GlobalProtect;corp;GlobalProtect
PROC;globalprotect;GlobalProtect;corp;GlobalProtect" ;;
    mesh)
      tunnels=("utun3 100.101.102.103 1")
      ident="NC;Connected;Tailscale;io.tailscale.ipn.macsys;tailscale;Tailscale;mesh;Tailscale
PROC;tailscale;Tailscale;mesh;Tailscale" ;;
    direct) ;;
    offline) def4=""; def6=""; v4=""; v6=""; ifaces="en0 1 - 0"; dns_if=""; dns_ns="" ;;
    *) echo "vpnglance: unknown demo state '$DEMO' (vpn leak proxy split mesh direct offline)" >&2; exit 2 ;;
  esac
}

# ---------- exit IP lookup ----------
# Prints "ip|ASN|org|CC" for one address family.
lookup() {
  local fam=$1 url body ip asn org cc
  if [ -n "$FIX" ]; then
    [ -f "$FIX/ip$fam.json" ] || return 0
    body=$(cat "$FIX/ip$fam.json")
  else
    case $IP_PROVIDER in
      ipinfo) if [ "$fam" = 4 ]; then url=https://ipinfo.io/json; else url=https://v6.ipinfo.io/json; fi ;;
      ipwhois) url=https://ipwho.is/ ;;
      ipify) if [ "$fam" = 4 ]; then url=https://api.ipify.org; else url=https://api6.ipify.org; fi ;;
      *) url=$IP_PROVIDER ;;
    esac
    body=$(curl "-$fam" -s --connect-timeout 2 -m 2.5 "$url" 2>/dev/null)
  fi
  [ -z "$body" ] && return 0
  jget() {
    local v
    v=$(sed -n "s/.*\"$1\" *: *\"\([^\"]*\)\".*/\1/p" <<<"$body" | head -1)
    [ -z "$v" ] && v=$(sed -n "s/.*\"$1\" *: *\([0-9][0-9]*\).*/\1/p" <<<"$body" | head -1)
    printf '%s' "$v"
  }
  case $body in
    *\{*)
      ip=$(jget ip); cc=$(jget country_code); [ -z "$cc" ] && cc=$(jget country)
      org=$(jget org); asn=$(jget asn)
      if [ -z "$asn" ]; then case $org in AS[0-9]*) asn=${org%% *}; org=${org#* } ;; esac; fi
      [ -n "$asn" ] && case $asn in AS*) ;; *) asn="AS$asn" ;; esac ;;
    *) ip=$(tr -cd '0-9a-fA-F:.' <<<"$body") ;;
  esac
  case $cc in [A-Z][A-Z]) ;; *) cc="" ;; esac
  case $ip in *[.:]*) printf '%s|%s|%s|%s\n' "$ip" "$asn" "$org" "$cc" ;; esac
}

exit_ips() {
  v4=""; v6=""; fresh=1; cache_age=0
  if [ "$PUBLIC_IP_LOOKUP" != 1 ] || { [ -z "$def4" ] && [ -z "$def6" ]; }; then fresh=0; return; fi
  local fp now c_ts c_fp c_v4 c_v6 t4 t6
  fp="$def4|$def6|${tunnels[*]}|$(grep '^NC;Conn' <<<"$ident" | tr '\n' ' ')"
  now=$(date +%s)
  [ -z "$FIX" ] && mkdir -p "$CACHE_DIR" 2>/dev/null && chmod 700 "$CACHE_DIR" 2>/dev/null
  if [ -z "$FIX" ] && [ "$MODE" = bar ] && [ "$FORCE" = 0 ] && [ -f "$CACHE_DIR/exit" ]; then
    { IFS= read -r c_ts; IFS= read -r c_fp; IFS= read -r c_v4; IFS= read -r c_v6; } <"$CACHE_DIR/exit"
    if [ "$c_fp" = "$fp" ] && [ $((now - ${c_ts:-0})) -lt "$CACHE_TTL" ] && [ -n "$c_v4$c_v6" ]; then
      v4=$c_v4; v6=$c_v6; fresh=0; cache_age=$((now - c_ts)); return
    fi
  fi
  if [ -n "$FIX" ]; then
    v4=$(lookup 4); [ -n "$def6" ] && v6=$(lookup 6)
    return
  fi
  t4="$CACHE_DIR/.v4.$$"; t6="$CACHE_DIR/.v6.$$"; : >"$t6"
  lookup 4 >"$t4" &
  [ -n "$def6" ] && lookup 6 >"$t6" &
  wait
  v4=$(cat "$t4"); v6=$(cat "$t6"); rm -f "$t4" "$t6"
  [ -n "$v4$v6" ] && printf '%s\n%s\n%s\n%s\n' "$now" "$fp" "$v4" "$v6" >"$CACHE_DIR/exit"
}

# KNOWN_EXITS="Name=ip,Name=prefix*"
known_exit() {
  local ip=$1 entry name pat rest=$KNOWN_EXITS
  [ -z "$ip" ] && return
  while [ -n "$rest" ]; do
    entry=${rest%%,*}; [ "$entry" = "$rest" ] && rest="" || rest=${rest#*,}
    name=${entry%%=*}; pat=${entry#*=}
    # shellcheck disable=SC2254
    case $ip in $pat) echo "$name"; return ;; esac
  done
}

# ---------- classify ----------
classify() {
  local l id kind cn st nm app
  nc_all=(); nc_up=(); clients=()
  while IFS= read -r l; do
    case $l in
      NC\;*) nc_all+=("${l#NC;}")
             case $l in NC\;Connected\;*|NC\;Connecting\;*) nc_up+=("${l#NC;}") ;; esac ;;
      PROC\;*) clients+=("${l#PROC;}") ;;
    esac
  done <<<"$ident"

  IFS='|' read -r ip4 asn4 org4 cc4 <<<"$v4"
  IFS='|' read -r ip6 asn6 org6 cc6 <<<"$v6"
  label4=$(known_exit "$ip4"); label6=$(known_exit "$ip6")

  # A v6 default route only counts if that interface really has a v6 address (macOS often points it at an idle utun).
  local t tn t4 t6 def6_real=0 def4_tun=0 def6_tun=0 def_tun="" def_tun_v4=""
  for t in "${tunnels[@]}"; do
    tn=${t%% *}; t4=$(echo "$t" | cut -d' ' -f2); t6=${t##* }
    if [ "$tn" = "$def4" ]; then def4_tun=1; def_tun=$tn; def_tun_v4=$t4; fi
    if [ "$tn" = "$def6" ] && [ "$t6" = 1 ]; then def6_tun=1; [ -z "$def_tun" ] && def_tun=$tn && def_tun_v4=$t4; fi
  done
  is_tun "$def4" || def4_tun=0
  if [ -n "$def6" ]; then
    if [ "$def6_tun" = 1 ]; then def6_real=1
    else
      def6_real=$(awk -v i="$def6" '$1==i{print $4; exit}' <<<"$ifaces"); def6_real=${def6_real:-0}
    fi
  fi

  full=0; { [ $def4_tun = 1 ] || [ $def6_tun = 1 ]; } && full=1

  # Who owns the default tunnel: address range first, then macOS VPN connections, then running clients.
  source=""; source_id=""; source_app=""; source_guess=0
  if [ $full = 1 ]; then
    if is_cgnat "$def_tun_v4"; then
      for l in "${nc_up[@]}" "${clients[@]}"; do
        id=$(echo "$l" | awk -F';' '{print (NF>=7)?$4:$1}')
        case $id in tailscale|netbird)
          source_id=$id; nm=$(vendor_field "$id" 2); source="$nm (exit node)"; source_app=$(vendor_field "$id" 6); break ;;
        esac
      done
    fi
    if [ -z "$source" ]; then
      for l in "${nc_up[@]}"; do
        IFS=';' read -r st cn t id nm kind app <<<"$l"
        [ "$kind" = mesh ] && continue
        source_id=$id; source_app=$app
        if [ "$id" = other ] || [ "$cn" = "$nm" ]; then source=$nm; else source="$nm ($cn)"; fi
        break
      done
    fi
    if [ -z "$source" ]; then
      for l in "${nc_up[@]}"; do
        IFS=';' read -r st cn t id nm kind app <<<"$l"
        source_id=$id; source="$nm (exit node)"; source_app=$app; break
      done
    fi
    if [ -z "$source" ]; then
      for l in "${clients[@]}"; do
        IFS=';' read -r id nm kind app <<<"$l"
        [ "$kind" = mesh ] && continue
        source_id=$id; source=$nm; source_app=$app; source_guess=1
        [ "$id" = singbox ] && has_client v2rayn && source="v2rayN TUN (sing-box)" && source_app=v2rayN
        [ "$id" = xray ] && has_client v2rayn && source="v2rayN TUN" && source_app=v2rayN
        break
      done
    fi
    [ -z "$source" ] && source="unknown app on $def_tun" && source_guess=0
  fi

  # Tunnels that are up but not the default route: overlays (mesh) or split tunnels.
  overlay=(); mesh=(); split_tun=0
  for t in "${tunnels[@]}"; do
    tn=${t%% *}; t4=$(echo "$t" | cut -d' ' -f2)
    [ "$tn" = "$def_tun" ] && continue
    local owner=""
    if is_cgnat "$t4"; then
      for l in "${nc_up[@]}" "${clients[@]}"; do
        id=$(echo "$l" | awk -F';' '{print (NF>=7)?$4:$1}')
        case $id in tailscale|netbird) owner=$id; break ;; esac
      done
    fi
    case $tn in feth*|zt*) has_client zerotier && owner=zerotier ;; esac
    if [ -n "$owner" ]; then
      [ "$owner" = "$source_id" ] && continue
      mesh+=("$(vendor_field "$owner" 2)|$tn $t4")
    else
      overlay+=("$t"); split_tun=1
    fi
  done
  # A connected non-mesh VPN that is not the default route is a split tunnel.
  for l in "${nc_up[@]}"; do
    IFS=';' read -r st cn t id nm kind app <<<"$l"
    [ "$kind" = mesh ] && continue
    [ $full = 1 ] && continue
    split_tun=1; split_name="$nm${cn:+ ($cn)}"; [ "$cn" = "$nm" ] && split_name=$nm
    [ -z "$source_app" ] && source_app=$app
  done
  for l in "${nc_up[@]}"; do
    IFS=';' read -r st cn t id nm kind app <<<"$l"
    [ "$kind" = mesh ] || continue
    [ "$id" = "$source_id" ] && continue
    case " ${mesh[*]} " in *"$nm|"*) ;; *) mesh+=("$nm|connected") ;; esac
  done

  sysproxy=0; { [ "$http_on" = 1 ] || [ "$https_on" = 1 ] || [ "$socks_on" = 1 ]; } && sysproxy=1
  pac_split=0; pac_proxy=0
  if [ "$pac_on" = 1 ]; then
    case ",$SPLIT_PAC_URLS," in *",$pac_url,"*) pac_split=1 ;; *) pac_proxy=1 ;; esac
  fi
  proxy_src=""
  if [ $sysproxy = 1 ]; then
    local hp p
    for hp in "$http_hp" "$https_hp" "$socks_hp"; do
      p=$(port_name "${hp##*:}"); [ -n "$p" ] && [ "$p" != SOCKS ] && proxy_src=$p && break
    done
    [ -z "$proxy_src" ] && proxy_src="system proxy"
  fi

  # Leak checks only apply while a full VPN is up.
  leak=""
  if [ $full = 1 ]; then
    if [ $def4_tun = 1 ] && [ $def6_tun = 0 ] && [ "$def6_real" = 1 ]; then
      leak="IPv6 is routed outside the tunnel (via $def6)"
    elif [ -n "$asn4" ] && [ -n "$asn6" ] && [ "$asn4" != "$asn6" ]; then
      leak="IPv6 exits via ${org6:-$asn6}, IPv4 via ${org4:-$asn4}"
    fi
    if [ -z "$leak" ] && [ -n "$HOME_ASN" ]; then
      case " $HOME_ASN " in
        *" $asn6 "*) [ -n "$asn6" ] && leak="IPv6 exits via your home ISP ($asn6)" ;;
      esac
      case " $HOME_ASN " in
        *" $asn4 "*) [ -n "$asn4" ] && leak="IPv4 exits via your home ISP ($asn4)" ;;
      esac
    fi
  fi
  dns_warn=""
  if [ $full = 1 ] && [ -n "$dns_if" ] && [ "$dns_if" != "-" ] && ! is_tun "$dns_if"; then
    dns_warn="DNS may bypass the tunnel: resolver ${dns_ns%%,*} is on $dns_if (heuristic)"
  fi

  offline=0
  if [ -z "$def4" ] && [ -z "$def6" ]; then offline=1
  elif [ "$PUBLIC_IP_LOOKUP" = 1 ] && [ -z "$ip4$ip6" ]; then offline=1; fi

  if [ $offline = 1 ]; then state=offline
  elif [ -n "$leak" ]; then state=leak
  elif [ $full = 1 ]; then state=vpn
  elif [ $sysproxy = 1 ] || [ $pac_proxy = 1 ]; then state=proxy
  elif [ $split_tun = 1 ] || [ $pac_split = 1 ]; then state="split"
  else state=direct; fi
}

has_client() { case $'\n'"$ident" in *$'\nPROC;'"$1"';'*) return 0 ;; esac; return 1; }
vendor_field() { awk -F';' -v i="$1" -v f="$2" '$1==i{print $f; exit}' <<<"$VENDORS"; }
rank() { case $1 in direct) echo 0 ;; split) echo 1 ;; proxy) echo 2 ;; vpn) echo 3 ;; leak) echo 4 ;; offline) echo 5 ;; *) echo 0 ;; esac; }

# ---------- extras ----------
run_extras() {
  extras_out=(); extra_notes=()
  [ "$EXTRAS" = 1 ] && [ -z "$DEMO" ] && [ -d "$EXTRAS_DIR" ] || return
  local f out l
  for f in "$EXTRAS_DIR"/*.sh; do
    [ -f "$f" ] || continue
    out=$(VPNGLANCE_MODE=$MODE VPNGLANCE_STATE=$state VPNGLANCE_SOURCE=$source \
          VPNGLANCE_DEFAULT_IF=$def4 VPNGLANCE_EXIT_IPV4=$ip4 VPNGLANCE_EXIT_IPV6=$ip6 \
          VPNGLANCE_SELF=$SELF /bin/bash "$f" 2>/dev/null)
    [ -z "$out" ] && continue
    local block=""
    while IFS= read -r l; do
      case $l in
        VPNGLANCE_STATE=*) l=${l#VPNGLANCE_STATE=}
          [ "$state" != offline ] && [ "$(rank "$l")" -gt "$(rank "$state")" ] && state=$l ;;
        VPNGLANCE_NOTE=*) extra_notes+=("${l#VPNGLANCE_NOTE=}") ;;
        *) block="$block$l"$'\n' ;;
      esac
    done <<<"$out"
    [ -n "$block" ] && extras_out+=("$block")
  done
}

verdict() {
  local note=""
  [ ${#extra_notes[@]} -gt 0 ] && note=" (${extra_notes[0]})"
  case $state in
    offline) if [ -z "$def4$def6" ]; then echo "Offline: no network route"; else echo "Offline: no route to the internet (exit IP lookup failed)"; fi ;;
    leak)    echo "VPN via $source is leaking" ;;
    vpn)     echo "Full VPN via $source$([ $source_guess = 1 ] && echo ', likely'): all traffic is tunneled" ;;
    proxy)   echo "System proxy on (${proxy_src:-PAC $pac_url}): apps that honour it are proxied, the rest go direct" ;;
    split)   if [ ${#extra_notes[@]} -gt 0 ]; then echo "Split: ${extra_notes[0]}, the rest goes direct"
             elif [ -n "$split_name" ]; then echo "Split tunnel: $split_name carries some traffic, the rest goes direct$note"
             elif [ $split_tun = 1 ]; then echo "Split tunnel: a tunnel is up but is not the default route$note"
             elif [ $pac_split = 1 ]; then echo "Split routing: a PAC file sends some sites through a proxy$note"
             else echo "Split routing$note"; fi ;;
    direct)  if [ ${#mesh[@]} -gt 0 ]; then echo "Direct: ${mesh[0]%%|*} mesh is up, but internet traffic goes direct"
             else echo "Direct: no VPN, tunnel or proxy"; fi ;;
  esac
}

ip_desc() {  # ip label
  local s=$1
  [ -z "$s" ] && { echo "none"; return; }
  [ -n "$2" ] && s="$s  ($2)"
  echo "$s"
}
org_desc() { local s="$2"; [ -n "$1" ] && s="$1${2:+ $2}"; [ -n "$3" ] && s="${s:+$s · }$3"; echo "$s"; }

jstr() { local s=$1; s=${s//\\/\\\\}; s=${s//\"/\\\"}; printf '"%s"' "$s"; }

learn_home() {
  if [ "$state" = vpn ] || [ "$state" = leak ]; then
    echo "vpnglance: a full VPN is up ($source). Turn it off, then run --learn-home again." >&2; exit 1
  fi
  local asns
  asns=$(printf '%s\n%s\n' "$asn4" "$asn6" | awk 'NF && !s[$0]++' | tr '\n' ' ' | sed 's/ $//')
  [ -z "$asns" ] && { echo "vpnglance: could not look up your ASN (is PUBLIC_IP_LOOKUP=1 and are you online?)" >&2; exit 1; }
  mkdir -p "$(dirname "$CONFIG")"
  touch "$CONFIG"
  if grep -q '^HOME_ASN=' "$CONFIG"; then
    sed -i '' "s/^HOME_ASN=.*/HOME_ASN=\"$asns\"/" "$CONFIG"
  else
    printf 'HOME_ASN="%s"\n' "$asns" >>"$CONFIG"
  fi
  echo "Saved HOME_ASN=\"$asns\" (${org4:-$org6}) to $CONFIG"
  exit 0
}

# ---------- main ----------
split_name=""
if [ -n "$DEMO" ]; then demo_data; fresh=1; cache_age=0; else collect; exit_ips; fi
classify
[ $LEARN = 1 ] && learn_home
run_extras

case $state in
  offline) icon=wifi.slash;                  word="Offline";     col="#D70015,#FF453A" ;;
  leak)    icon=exclamationmark.shield.fill; word="VPN·v6 leak"; col="#C93400,#FF9F0A" ;;
  vpn)     icon=lock.shield.fill;            word="VPN";         col="#1E8E3E,#30D158" ;;
  proxy)   icon=arrow.triangle.branch;       word="Proxy";       col="#A05A00,#FFD60A" ;;
  split)   icon=shield.lefthalf.filled;      word="Split";       col="#0A64D6,#0A84FF" ;;
  *)       icon=shield;                      word="Direct";      col="" ;;
esac
case $leak in IPv4*) word="VPN·leak" ;; esac

# ---------- JSON ----------
if [ "$MODE" = json ]; then
  jlist() { local first=1 x; printf '['; for x in "$@"; do [ $first = 1 ] || printf ','; first=0; jstr "$x"; done; printf ']'; }
  exitj() { [ -z "$1" ] && { printf 'null'; return; }; printf '{"ip":%s,"asn":%s,"org":%s,"country":%s,"label":%s}' "$(jstr "$1")" "$(jstr "$2")" "$(jstr "$3")" "$(jstr "$4")" "$(jstr "$5")"; }
  ncn=(); for l in "${nc_all[@]}"; do IFS=';' read -r st cn t id nm kind app <<<"$l"; ncn+=("$cn: $st [$nm]"); done
  cln=(); for l in "${clients[@]}"; do cln+=("$(echo "$l" | cut -d';' -f2)"); done
  msh=(); for l in "${mesh[@]}"; do msh+=("${l%%|*}"); done
  tun=(); for t in "${tunnels[@]}"; do tun+=("${t% *}"); done
  printf '{"version":%s,"state":%s,"title":%s,"verdict":%s,"source":%s,"leak":%s,"dns_warning":%s,' \
    "$(jstr "$VERSION")" "$(jstr "$state")" "$(jstr "$word")" "$(jstr "$(verdict)")" "$(jstr "$source")" "$(jstr "$leak")" "$(jstr "$dns_warn")"
  printf '"exit":{"ipv4":%s,"ipv6":%s},' "$(exitj "$ip4" "$asn4" "$org4" "$cc4" "$label4")" "$(exitj "$ip6" "$asn6" "$org6" "$cc6" "$label6")"
  printf '"routing":{"default_v4":%s,"default_v6":%s,"dns":%s},' "$(jstr "$def4")" "$(jstr "$def6")" "$(jstr "$dns_ns")"
  printf '"tunnels":%s,"vpn_connections":%s,"clients":%s,"mesh":%s,' "$(jlist "${tun[@]}")" "$(jlist "${ncn[@]}")" "$(jlist "${cln[@]}")" "$(jlist "${msh[@]}")"
  printf '"proxy":{"pac":%s,"http":%s,"https":%s,"socks":%s}}\n' \
    "$(jstr "$([ "$pac_on" = 1 ] && echo "$pac_url")")" "$(jstr "$([ "$http_on" = 1 ] && echo "$http_hp")")" \
    "$(jstr "$([ "$https_on" = 1 ] && echo "$https_hp")")" "$(jstr "$([ "$socks_on" = 1 ] && echo "$socks_hp")")"
  exit 0
fi

# ---------- plain report ----------
if [ "$MODE" = report ]; then
  B=$'\033[1m'; R=$'\033[0m'; D=$'\033[2m'
  case $state in vpn) C=$'\033[32m' ;; leak|proxy) C=$'\033[33m' ;; offline) C=$'\033[31m' ;; split) C=$'\033[34m' ;; *) C="" ;; esac
  if [ ! -t 1 ] || [ -n "${NO_COLOR:-}" ]; then B=""; R=""; C=""; D=""; fi
  h() { echo; echo "${B}$1${R}"; }
  echo "${B}${C}$(verdict)${R}"
  [ -n "$DEMO" ] && echo "(demo: $DEMO)"
  [ -n "$leak" ] && echo "Leak: $leak"
  [ -n "$dns_warn" ] && echo "Warning: $dns_warn"
  h "Exit"
  if [ "$PUBLIC_IP_LOOKUP" != 1 ]; then echo "  lookups disabled (PUBLIC_IP_LOOKUP=0)"
  else
    echo "  IPv4  $(ip_desc "$ip4" "$label4")${ip4:+  ${D}$(org_desc "$asn4" "$org4" "$cc4")${R}}"
    echo "  IPv6  $(ip_desc "$ip6" "$label6")${ip6:+  ${D}$(org_desc "$asn6" "$org6" "$cc6")${R}}"
  fi
  h "Routing"
  echo "  default v4: ${def4:-none}$(is_tun "$def4" && echo '  (tunnel)')"
  echo "  default v6: ${def6:-none}$(is_tun "$def6" && echo '  (tunnel)')"
  [ -n "$dns_ns" ] && echo "  DNS:        $dns_ns${dns_if:+ via $dns_if}"
  h "Tunnels"
  [ ${#tunnels[@]} = 0 ] && echo "  none"
  for t in "${tunnels[@]}"; do echo "  ${t% *}$([ "${t%% *}" = "$def4" ] && echo '  (default route)')"; done
  for t in "${tunnels_down[@]}"; do echo "  $t  (down)"; done
  for m in "${mesh[@]}"; do echo "  ${m%%|*}: mesh only, not routing internet traffic"; done
  h "VPN connections"
  [ ${#nc_all[@]} = 0 ] && echo "  none configured"
  for l in "${nc_all[@]}"; do IFS=';' read -r st cn t id nm kind app <<<"$l"; echo "  $cn  [$nm]  $st"; done
  h "Proxy"
  pr() { if [ "$1" = 1 ]; then echo "  $2 on   $3"; else echo "  $2 off"; fi; }
  pr "$pac_on" "PAC  " "$pac_url"; pr "$http_on" "HTTP " "$http_hp"; pr "$https_on" "HTTPS" "$https_hp"; pr "$socks_on" "SOCKS" "$socks_hp"
  h "Clients running"
  [ ${#clients[@]} = 0 ] && echo "  none"
  for l in "${clients[@]}"; do echo "  $(echo "$l" | cut -d';' -f2)"; done
  for b in "${extras_out[@]}"; do
    echo
    printf '%s' "$b" | sed -e 's/ | .*$//' -e 's/^---$//' -e 's/^--*//' -e '1s/^/'"$B"'/' -e '1s/$/'"$R"'/'
  done
  exit 0
fi

# ---------- SwiftBar ----------
OK="#1E8E3E,#30D158"; WARN="#C93400,#FF9F0A"; DIM="#8E8E93,#8E8E93"
title=$word; [ "$TITLE_STYLE" = icon ] && title=""
if [ -n "$col" ]; then echo "$title | sfimage=$icon sfcolor=$col color=$col"; else echo "$title | sfimage=$icon"; fi
echo "---"
echo "$(verdict) | size=13"
[ -n "$leak" ] && echo "$leak | sfimage=exclamationmark.triangle.fill sfcolor=$WARN color=$WARN size=12"
[ -n "$dns_warn" ] && echo "$dns_warn | sfimage=exclamationmark.triangle sfcolor=$WARN color=$WARN size=12"
[ -n "$DEMO" ] && echo "Demo data: $DEMO | size=11 color=$DIM"

sect() { echo "---"; echo "$1 | size=11 color=$DIM"; }
copy() { [ -n "$1" ] && printf 'shell="%s" param1=--copy param2=%s terminal=false' "$SELF" "$1"; }

sect "Exit"
if [ "$PUBLIC_IP_LOOKUP" != 1 ]; then
  echo "Lookups disabled | size=12 sfimage=eye.slash color=$DIM"
else
  for fam in 4 6; do
    if [ $fam = 4 ]; then ip=$ip4; asn=$asn4; org=$org4; cc=$cc4; lab=$label4; else ip=$ip6; asn=$asn6; org=$org6; cc=$cc6; lab=$label6; fi
    c=""; [ -n "$lab" ] && c="color=$OK"
    case $leak in IPv$fam*) c="color=$WARN" ;; esac
    if [ -n "$ip" ]; then
      echo "$(flag "$cc") IPv$fam  $ip${lab:+  · $lab} | font=Menlo size=12 $c $(copy "$ip")"
      d=$(org_desc "$asn" "$org" ""); [ -n "$d" ] && echo "$d | size=11 color=$DIM $(copy "$asn")"
    else
      echo "IPv$fam  none | font=Menlo size=12 color=$DIM"
    fi
  done
  [ "$fresh" = 0 ] && echo "cached ${cache_age}s ago | size=10 color=$DIM"
fi

sect "Routing"
echo "Default v4 → ${def4:-none}$(is_tun "$def4" && echo '  (tunnel)') | font=Menlo size=12 sfimage=arrow.right.circle"
echo "Default v6 → ${def6:-none}$(is_tun "$def6" && echo '  (tunnel)') | font=Menlo size=12 sfimage=arrow.right.circle"
[ -n "$dns_ns" ] && echo "DNS ${dns_ns}${dns_if:+ via $dns_if} | font=Menlo size=12 sfimage=server.rack $(copy "$dns_ns")"

sect "Tunnels"
[ ${#tunnels[@]} = 0 ] && [ ${#mesh[@]} = 0 ] && echo "none | size=12 sfimage=minus.circle color=$DIM"
for t in "${tunnels[@]}"; do
  tn=${t%% *}; ta=$(echo "$t" | cut -d' ' -f2); [ "$ta" = "-" ] && ta="(IPv6 only)"
  case " ${mesh[*]} " in *"|$tn "*) continue ;; esac
  if [ "$tn" = "$def4" ] || [ "$tn" = "$def6" ]; then
    echo "$tn  $ta  · default route | font=Menlo size=12 sfimage=lock.fill sfcolor=$OK $(copy "$ta")"
  else
    echo "$tn  $ta | font=Menlo size=12 sfimage=point.3.connected.trianglepath.dotted $(copy "$ta")"
  fi
done
for m in "${mesh[@]}"; do
  mi=${m#*|}; [ "$mi" = connected ] && mi="" || mi="  ${mi}"
  echo "${m%%|*}${mi}  · mesh only | font=Menlo size=12 sfimage=circle.hexagongrid $(copy "${mi##* }")"
done
if [ ${#tunnels_down[@]} -gt 0 ]; then
  echo "${#tunnels_down[@]} idle tunnel interface(s) | size=11 color=$DIM"
  for t in "${tunnels_down[@]}"; do echo "--$t (down) | font=Menlo size=12"; done
fi

sect "VPN connections"
[ ${#nc_all[@]} = 0 ] && echo "none configured in macOS | size=12 sfimage=minus.circle color=$DIM"
for l in "${nc_all[@]}"; do
  IFS=';' read -r st cn t id nm kind app <<<"$l"
  case $st in
    Connected) echo "$cn$([ "$cn" != "$nm" ] && echo "  · $nm") | size=12 sfimage=lock.fill sfcolor=$OK color=$OK" ;;
    Connecting) echo "$cn$([ "$cn" != "$nm" ] && echo "  · $nm") (connecting) | size=12 sfimage=hourglass" ;;
    *) echo "$cn$([ "$cn" != "$nm" ] && echo "  · $nm") | size=12 sfimage=lock.open color=$DIM" ;;
  esac
done

sect "Proxy"
if [ "$pac_on" != 1 ] && [ "$http_on" != 1 ] && [ "$https_on" != 1 ] && [ "$socks_on" != 1 ]; then
  echo "System proxy off | size=12 sfimage=circle color=$DIM"
fi
pl() {
  [ "$1" = 1 ] || return
  local n; n=$(port_name "${3##*:}")
  echo "$2  $3${n:+  · $n} | font=Menlo size=12 sfimage=checkmark.circle.fill $(copy "$3")"
}
pl "$pac_on" "PAC  " "$pac_url"; pl "$http_on" "HTTP " "$http_hp"; pl "$https_on" "HTTPS" "$https_hp"; pl "$socks_on" "SOCKS" "$socks_hp"
if [ ${#clients[@]} -gt 0 ]; then
  names=""; for l in "${clients[@]}"; do names="${names:+$names, }$(echo "$l" | cut -d';' -f2)"; done
  echo "Running: $names | size=11 color=$DIM"
fi

for b in "${extras_out[@]}"; do echo "---"; printf '%s' "$b"; done

sect "Actions"
if [ -n "$source_app" ] && { [ -n "$FIX$DEMO" ] || [ -d "/Applications/$source_app.app" ] || [ -d "/Applications/$source_app/$source_app.app" ]; }; then
  echo "Open $source_app | sfimage=arrow.up.forward.app shell=/usr/bin/open param1=-a param2=\"$source_app\" terminal=false"
fi
echo "Refresh | sfimage=arrow.clockwise shell=\"$SELF\" param1=--clear-cache terminal=false refresh=true"
echo "Open Network Settings | sfimage=network shell=/usr/bin/open param1=x-apple.systempreferences:com.apple.Network-Settings.extension terminal=false"
echo "Run full report in Terminal | sfimage=terminal shell=\"$SELF\" param1=--report terminal=true"
echo "Copy report | sfimage=doc.on.doc shell=\"$SELF\" param1=--copy-report terminal=false"
