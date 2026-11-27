#!/usr/bin/env python3
"""Regenerate tests/fixtures/*. Every value is a documentation address (RFC 5737 / 3849) or a private range."""
import json, os, shutil

ROOT = os.path.join(os.path.dirname(__file__), "..", "tests", "fixtures")

def route(iface, gw="192.168.1.1"):
    return f"""   route to: default
destination: default
       mask: default
    gateway: {gw}
  interface: {iface}
      flags: <UP,GATEWAY,DONE,STATIC,PRCLONING,GLOBAL>
 recvpipe  sendpipe  ssthresh  rtt,msec    rttvar  hopcount      mtu     expire
       0         0         0         0         0         0      1500         0
"""

def iface(name, up=True, v4=None, v6=None, ll=True):
    flags = "8051<UP,POINTOPOINT,RUNNING,MULTICAST>" if up else "8050<POINTOPOINT,RUNNING,MULTICAST>"
    if name.startswith("en"):
        flags = "8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST>"
    out = f"{name}: flags={flags} mtu 1500\n\toptions=6460<TSO4,TSO6,CHANNEL_IO>\n"
    if ll:
        out += f"\tinet6 fe80::1c2:3d4:5e6:7f8%{name} prefixlen 64 scopeid 0x10 \n"
    if v4:
        out += f"\tinet {v4} --> {v4} netmask 0xffffffff\n" if not name.startswith("en") else f"\tinet {v4} netmask 0xffffff00 broadcast 192.168.1.255\n"
    if v6:
        out += f"\tinet6 {v6} prefixlen 64 autoconf secured \n"
    out += "\tnd6 options=201<PERFORMNUD,DAD>\n"
    return out

BASE_IF = "lo0: flags=8049<UP,LOOPBACK,RUNNING,MULTICAST> mtu 16384\n\tinet 127.0.0.1 netmask 0xff000000\n\tinet6 ::1 prefixlen 128 \n" + \
    iface("en0", v4="192.168.1.20", v6="2001:db8:1234:1::20") + \
    "".join(iface(f"utun{i}") for i in range(4))

NC_HEAD = "Available network connection services in the current set (*=enabled):\n"
def nc(status, name, typ, uuid="00000000-0000-0000-0000-00000000000"):
    kind = "IPSec" if typ in ("IPSec", "IKEv2") else f"VPN ({typ})"
    br = typ if typ in ("IPSec", "IKEv2") else f"VPN:{typ}"
    return f'* ({status})      {uuid}1 {kind} "{name}"              [{br}]\n'

def proxy(**kw):
    out = "<dictionary> {\n  ExceptionsList : <array> {\n    0 : *.local\n  }\n  FTPPassive : 1\n"
    for k, v in kw.items():
        out += f"  {k} : {v}\n"
    return out + "}\n"

def dns(ns, ifn=None):
    out = "DNS configuration\n\nresolver #1\n"
    for i, n in enumerate(ns):
        out += f"  nameserver[{i}] : {n}\n"
    if ifn:
        out += f"  if_index : 17 ({ifn})\n"
    return out + "  flags    : Request A records, Request AAAA records\n  reach    : 0x00000002 (Reachable)\n  order    : 200000\n\nresolver #2\n  domain   : local\n  options  : mdns\n"

PS_BASE = ["/sbin/launchd", "/usr/libexec/logd", "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder",
           "/Applications/Safari.app/Contents/MacOS/Safari"]

def ipinfo(ip, asn, org, cc):
    return json.dumps({"ip": ip, "city": "Example", "country": cc, "org": f"{asn} {org}", "timezone": "UTC"}, indent=2)

HOME4 = ("198.51.100.23", "AS64500", "Example Broadband", "GB")
HOME6 = ("2001:db8:1234:1::20", "AS64500", "Example Broadband", "GB")

def write(case, files):
    d = os.path.join(ROOT, case)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    defaults = {"route4": route("en0"), "route6": route("en0", "fe80::1%en0"), "ifconfig": BASE_IF,
                "nc_list": NC_HEAD, "proxy": proxy(), "dns": dns(["192.168.1.1"], "en0"),
                "ps": "\n".join(PS_BASE) + "\n", "ip4.json": ipinfo(*HOME4), "ip6.json": ipinfo(*HOME6)}
    defaults.update(files)
    for k, v in defaults.items():
        if v is None:
            continue
        p = os.path.join(d, k)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(v)
        if k.endswith(".sh"):
            os.chmod(p, 0o755)

def tun_case(case, tun, v4, ncline, procs, exit4, exit6=None, extra=None, def6_tun=True, v6tun="fd00:64::2"):
    files = {"route4": route(tun, v4), "route6": route(tun if def6_tun else "en0", "fe80::1%en0"),
             "ifconfig": BASE_IF + iface(tun, v4=v4, v6=v6tun),
             "nc_list": NC_HEAD + ncline, "ps": "\n".join(PS_BASE + procs) + "\n",
             "dns": dns(["10.64.0.1"], tun), "ip4.json": ipinfo(*exit4),
             "ip6.json": ipinfo(*exit6) if exit6 else None}
    files.update(extra or {})
    write(case, files)

VPS4 = ("203.0.113.10", "AS64510", "Example Cloud GmbH", "DE")
VPS6 = ("2001:db8:ffff::10", "AS64510", "Example Cloud GmbH", "DE")

write("direct", {})
write("offline", {"route4": "route: writing to routing socket: not in table\n", "route6": "",
                  "ifconfig": BASE_IF.replace("\tinet 192.168.1.20 netmask 0xffffff00 broadcast 192.168.1.255\n", ""),
                  "ip4.json": None, "ip6.json": None, "dns": ""})
write("mesh-tailscale", {"ifconfig": BASE_IF + iface("utun5", v4="100.101.102.103", v6="fd7a:115c:a1e0::1"),
                         "nc_list": NC_HEAD + nc("Connected", "Tailscale", "io.tailscale.ipn.macsys"),
                         "ps": "\n".join(PS_BASE + ["/Applications/Tailscale.app/Contents/MacOS/Tailscale"]) + "\n"})
write("split-globalprotect", {"ifconfig": BASE_IF + iface("utun6", v4="10.20.30.40", ll=False),
                              "nc_list": NC_HEAD + nc("Connected", "Work VPN", "com.paloaltonetworks.GlobalProtect.client.extension"),
                              "ps": "\n".join(PS_BASE + ["/Applications/GlobalProtect.app/Contents/Resources/PanGPS"]) + "\n"})
write("proxy-v2rayn", {"proxy": proxy(HTTPEnable=1, HTTPProxy="127.0.0.1", HTTPPort=10808, HTTPSEnable=1, HTTPSProxy="127.0.0.1",
                                      HTTPSPort=10808, SOCKSEnable=1, SOCKSProxy="127.0.0.1", SOCKSPort=10808),
                       "ps": "\n".join(PS_BASE + ["/Applications/v2rayN.app/Contents/MacOS/v2rayN",
                                                   "/Applications/v2rayN.app/Contents/MacOS/bin/xray/xray run -c config.json"]) + "\n"})
write("pac-split", {"proxy": proxy(ProxyAutoConfigEnable=1, ProxyAutoConfigURLString="http://127.0.0.1:8079/split.pac"),
                    "config": 'SPLIT_PAC_URLS="http://127.0.0.1:8079/split.pac"\n'})
write("pac-proxy", {"proxy": proxy(ProxyAutoConfigEnable=1, ProxyAutoConfigURLString="http://wpad.example.com/proxy.pac")})
tun_case("vpn-wireguard", "utun7", "10.70.0.2", nc("Connected", "Home server", "com.wireguard.macos") + nc("Disconnected", "Backup", "org.amnezia.awg"),
         ["/Applications/WireGuard.app/Contents/MacOS/WireGuard"], VPS4, VPS6,
         {"config": 'KNOWN_EXITS="Home server=203.0.113.10,Home server v6=2001:db8:ffff:*"\n'})
tun_case("vpn-tailscale-exit", "utun5", "100.101.102.103", nc("Connected", "Tailscale", "io.tailscale.ipn.macos"),
         ["/Applications/Tailscale.app/Contents/MacOS/Tailscale"], ("192.0.2.50", "AS64501", "Example Fiber", "SE"))
tun_case("vpn-warp", "utun8", "172.16.0.2", nc("Connected", "Cloudflare WARP", "com.cloudflare.1dot1dot1dot1.macos"),
         ["/Applications/Cloudflare WARP.app/Contents/MacOS/Cloudflare WARP", "/Applications/Cloudflare WARP.app/Contents/Resources/CloudflareWARP"],
         ("192.0.2.80", "AS13335", "Cloudflare, Inc.", "NL"), ("2001:db8:c0f::80", "AS13335", "Cloudflare, Inc.", "NL"))
tun_case("vpn-globalprotect", "utun4", "10.20.30.40", "",
         ["/Applications/GlobalProtect.app/Contents/Resources/PanGPS", "/Applications/GlobalProtect.app/Contents/MacOS/GlobalProtect"],
         ("192.0.2.90", "AS64502", "Example Corp", "US"), ("2001:db8:c0::90", "AS64502", "Example Corp", "US"))
tun_case("vpn-mesh-sidecar", "utun7", "10.70.0.2", nc("Connected", "Home server", "com.wireguard.macos") + nc("Connected", "Tailscale", "io.tailscale.ipn.macsys"),
         [], VPS4, VPS6, {"ifconfig": BASE_IF + iface("utun7", v4="10.70.0.2", v6="fd00:64::2") + iface("utun5", v4="100.101.102.103")})
tun_case("leak-v6-route", "utun7", "10.70.0.2", nc("Connected", "Home server", "com.wireguard.macos"), [], VPS4, HOME6, def6_tun=False, v6tun=None)
tun_case("leak-v6-asn", "utun7", "10.70.0.2", nc("Connected", "Home server", "com.wireguard.macos"), [], VPS4, HOME6)
tun_case("leak-home-asn", "utun9", "10.8.0.6", "", ["/opt/homebrew/opt/openvpn/sbin/openvpn --config client.ovpn"], HOME4, None,
         {"config": 'HOME_ASN="AS64500"\n'}, v6tun=None)
tun_case("dns-outside", "utun7", "10.70.0.2", nc("Connected", "Home server", "com.wireguard.macos"), [], VPS4, VPS6,
         {"dns": dns(["192.168.1.1"], "en0")})
write("lookup-off", {"config": "PUBLIC_IP_LOOKUP=0\n", "ip4.json": None, "ip6.json": None})
write("extras-hint", {"extras.d/10-example.sh": "#!/bin/bash\necho 'Example extra | size=11'\necho 'item one | sfimage=star'\necho 'VPNGLANCE_STATE=split'\necho 'VPNGLANCE_NOTE=only example.com is tunneled'\n"})
print("ok")
