# vpnglance

**Is this Mac really on the VPN?** vpnglance answers that from the menu bar. It tells a full VPN apart from a split tunnel, a system proxy, a mesh network and a plain direct connection, and it warns you when IPv6 slips out around the tunnel.

It's a single bash script that runs as a [SwiftBar](https://swiftbar.app) plugin and doubles as a command-line tool. No daemon, no dependencies beyond what macOS ships with.

![Menu bar states in light and dark mode](docs/screenshots/states.png)

<p>
  <img src="docs/screenshots/dropdown-vpn-light.png" width="49%" alt="Dropdown while on a WireGuard VPN, light mode">
  <img src="docs/screenshots/dropdown-leak-dark.png" width="49%" alt="Dropdown during an IPv6 leak, dark mode">
</p>

## Features

- **Six clear states**: VPN, VPN leak, Proxy, Split, Direct and Offline, each with its own SF Symbol and colour that reads well in light and dark menu bars.
- **Knows your VPN app**: names WireGuard, Tailscale, Mullvad, WARP, GlobalProtect and about twenty others, and gives you a button to open it.
- **Leak checks**: flags IPv6 that is routed around the tunnel or exits through a different network than IPv4, and exits through your own home ISP.
- **Exit details**: public IPv4 and IPv6 with ASN, organisation and country flag. Click to copy.
- **Fast**: about 0.2 s per refresh when cached and under 3 s cold. The cache resets as soon as a route, tunnel or VPN connection changes.
- **Private by default**: one HTTPS lookup to a single provider, cached. Turn it off and nothing leaves your Mac.
- **Hackable**: drop a script in `extras.d/` to add your own menu section or influence the state.
- **CLI**: `vpnglance --report` for a readable summary and `--json` for scripts.

## States

| Title | Meaning |
|---|---|
| **VPN** | The default route goes through a tunnel. All traffic is tunneled. |
| **VPN·v6 leak** | A full VPN is up, but IPv6 (or, with `HOME_ASN`, IPv4) gets out another way. |
| **Proxy** | A system HTTP, HTTPS, SOCKS or PAC proxy is on. Apps that honour it are proxied, the rest go direct. |
| **Split** | A tunnel is up but is not the default route, so only some traffic uses it. |
| **Direct** | No VPN, tunnel or proxy. A mesh network such as Tailscale without an exit node still counts as direct. |
| **Offline** | No route to the internet. |

## Supported VPNs and clients

| Client | Detected by | Notes |
|---|---|---|
| WireGuard | macOS VPN connection, `wireguard-go` | |
| AmneziaWG | macOS VPN connection, `amneziawg-go` | |
| Tailscale | macOS VPN connection, `tailscaled` | Exit node shows as VPN; tailnet-only shows as mesh |
| NetBird | macOS VPN connection, `netbird` | Same as Tailscale |
| ZeroTier | `zerotier-one` | Mesh |
| Mullvad, Proton VPN, NordVPN, Surfshark, ExpressVPN | macOS VPN connection, app process | |
| Cloudflare WARP | macOS VPN connection, app process | |
| OpenVPN, OpenVPN Connect, Tunnelblick | macOS VPN connection, `openvpn` | |
| GlobalProtect, Cisco Secure Client / AnyConnect | macOS VPN connection, `PanGPS` / `vpnagentd` | Full or split tunnel |
| v2rayN, sing-box, Clash (Verge, mihomo), Hiddify, Xray, Hysteria, tun2socks | process, proxy port | TUN mode shows as VPN, system-proxy mode as Proxy |
| IKEv2 / IPsec / L2TP | built-in macOS VPN | |

Anything else that creates a tunnel still shows up correctly. It is just labelled with the connection name, or as "unknown app on utunN".

## Install

```sh
brew install --cask swiftbar          # if you don't have SwiftBar yet
git clone https://github.com/asadtariq96/vpnglance.git
cd vpnglance
./install.sh
```

`install.sh` offers to install SwiftBar for you if it's missing. It then copies the plugin into SwiftBar's plugin folder, creates `~/.config/vpnglance/config`, and links a `vpnglance` command into `~/.local/bin` when that folder exists. Options:

```
--plugin-dir DIR   SwiftBar plugin folder (default: the one SwiftBar uses)
--interval 15s     refresh interval
--link             symlink instead of copy, handy while hacking on it
--yes              don't ask before running brew
```

Remove it with `./uninstall.sh` (add `--purge` to delete your config too).

vpnglance needs macOS, `/bin/bash` (the stock 3.2 is fine) and `curl`. Nothing else.

## CLI

```sh
vpnglance --report        # readable summary, always a fresh lookup
vpnglance --json          # machine-readable state
vpnglance --demo leak     # fake data: vpn, leak, proxy, split, mesh, direct, offline
vpnglance --learn-home    # save your ISP's ASN as HOME_ASN (run with the VPN off)
```

```text
$ vpnglance --report
Full VPN via WireGuard (Home server): all traffic is tunneled

Exit
  IPv4  203.0.113.10  (Home server)  AS64510 Example Cloud GmbH · DE
  IPv6  2001:db8:ffff::10  (Home server)  AS64510 Example Cloud GmbH · DE

Routing
  default v4: utun5  (tunnel)
  default v6: utun5  (tunnel)
  DNS:        10.64.0.1 via utun5
...
```

## Configuration

`~/.config/vpnglance/config` is a plain shell file. Every key is optional.

| Key | Default | What it does |
|---|---|---|
| `PUBLIC_IP_LOOKUP` | `1` | `0` turns off every third-party request. Exit details and the ASN leak checks go away; routing-based checks still work. |
| `IP_PROVIDER` | `ipinfo` | `ipinfo`, `ipwhois`, `ipify` (IP only, no ASN), or a URL that returns ipinfo-style JSON |
| `CACHE_TTL` | `60` | Seconds to reuse exit-IP results |
| `TITLE_STYLE` | `text` | `icon` hides the word and shows only the symbol |
| `HOME_ASN` | empty | Your ISP's ASN(s). An exit through it while the VPN is up counts as a leak. `--learn-home` fills it in. |
| `KNOWN_EXITS` | empty | Labels for exits you recognise: `"Home server=203.0.113.10,Home server=2001:db8:1234:*"` |
| `SPLIT_PAC_URLS` | empty | PAC URLs that only route some sites. They show as Split instead of Proxy. |
| `DNS_CHECK` | `1` | Warn when the system resolver sits outside the tunnel |
| `EXTRAS` | `1` | Run scripts from `extras.d/` |

See [`config.example`](config.example) for a commented copy.

## Extras

Every `*.sh` in `~/.config/vpnglance/extras.d/` runs on each refresh, in name order. Whatever it prints becomes its own menu section, in [SwiftBar's line format](https://github.com/swiftbar/SwiftBar#plugin-api). Two special lines let an extra influence the result:

```sh
echo "VPNGLANCE_STATE=split"                 # raise the state (split, proxy or vpn); never lowers it
echo "VPNGLANCE_NOTE=only GitHub is tunneled"  # added to the split verdict
```

Extras get `VPNGLANCE_MODE`, `VPNGLANCE_STATE`, `VPNGLANCE_SOURCE`, `VPNGLANCE_DEFAULT_IF`, `VPNGLANCE_EXIT_IPV4`, `VPNGLANCE_EXIT_IPV6` and `VPNGLANCE_SELF` in their environment. In `--report` mode the `| key=value` parameters are stripped for you.

[`extras/git-proxy.sh`](extras/git-proxy.sh) is a complete example. It shows whether git sends `github.com` and `gitlab.com` through a proxy:

```sh
cp extras/git-proxy.sh ~/.config/vpnglance/extras.d/50-git-proxy.sh
```

Keep extras quick. They run on every refresh.

## Privacy

With the defaults, each refresh that misses the cache makes two HTTPS requests to **ipinfo.io**: `https://ipinfo.io/json` over IPv4 and `https://v6.ipinfo.io/json` over IPv6. They return your public IP, ASN, organisation and country. ipinfo.io sees your exit IP, which is how any website sees you. No key, account or identifier is sent.

- `IP_PROVIDER=ipwhois` uses `https://ipwho.is/` instead. `IP_PROVIDER=ipify` uses `api.ipify.org` and `api6.ipify.org`, which return only the IP.
- `PUBLIC_IP_LOOKUP=0` stops all of it. vpnglance then reads local system state only: routes, interfaces, `scutil` and the process list.
- Results are cached in `~/Library/Caches/vpnglance`, readable only by you.
- vpnglance sends nothing else anywhere: no telemetry and no update checks.

## How detection works

1. **Routes.** `route get default` for IPv4 and IPv6. If the default route is a `utun`, `ipsec`, `ppp` or `tun` interface, you're on a full VPN. This also catches VPNs that install `0.0.0.0/1` + `128.0.0.0/1` instead of a real default route. An IPv6 default that points at a tunnel with no IPv6 address is ignored, since macOS often parks it on an idle `utun`.
2. **Tunnels.** `ifconfig` lists tunnel interfaces that are up and have an address. A tunnel that isn't the default route is a split tunnel, or a mesh network if its address is in Tailscale/NetBird's `100.64.0.0/10` range or it is a ZeroTier interface.
3. **Who.** `scutil --nc list` names the macOS VPN connections and their app bundle IDs. If there are none, the running processes give a likely answer (marked "likely").
4. **Proxy.** `scutil --proxy` for HTTP, HTTPS, SOCKS and PAC, with common local ports labelled (10808 v2rayN, 7890 Clash, 1080 SOCKS…).
5. **Leaks.** While a full VPN is up: IPv6 routed outside the tunnel; IPv6 exiting via a different ASN than IPv4; any exit in `HOME_ASN`. `scutil --dns` adds a DNS hint, which is a heuristic.

## Development

```sh
tests/run.sh                                   # all fixtures, with /bin/bash 3.2
BASH_BIN=/opt/homebrew/bin/bash tests/run.sh   # same, with a newer bash
shellcheck vpnglance.15s.sh install.sh uninstall.sh extras/*.sh tests/run.sh
python3 scripts/make-fixtures.py               # regenerate tests/fixtures
swift scripts/render-screenshots.swift         # regenerate docs/screenshots from --demo
```

Tests run the plugin against recorded command output. `VPNGLANCE_FIXTURES=dir` makes it read `route4`, `route6`, `ifconfig`, `nc_list`, `proxy`, `dns`, `ps`, `ip4.json` and `ip6.json` from `dir` instead of running the real commands. To add a VPN client, add a line to `VENDORS` in the plugin and a fixture that shows it.

The screenshots are drawn offscreen from `--demo` output, so they never capture your real screen.

## Contributing

Issues and pull requests are welcome, especially fixtures recorded from VPN clients that aren't covered yet. Please scrub real IPs first: use `203.0.113.0/24`, `198.51.100.0/24` and `2001:db8::/32`. Keep the script bash 3.2 compatible and shellcheck clean.

## License

[MIT](LICENSE)
