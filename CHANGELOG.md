# Changelog

## 0.1.0 (2026-11-28)

First release.

- Menu bar states: VPN, VPN leak, Proxy, Split, Direct, Offline.
- Detects WireGuard, Tailscale, Mullvad, Proton VPN, NordVPN, Surfshark, ExpressVPN, Cloudflare WARP, OpenVPN, Tunnelblick, AmneziaWG, v2rayN, sing-box, Clash, Hiddify, Xray, GlobalProtect, Cisco Secure Client, NetBird, ZeroTier and built-in IKEv2/IPsec.
- Mesh networks (Tailscale, NetBird, ZeroTier) without an exit node show as an info line, not as a VPN.
- Exit IP, ASN, organisation and country flag, cached and invalidated on route changes.
- IPv6 leak checks: routing, ASN mismatch, and optional home-ISP ASN (`--learn-home`).
- DNS-outside-the-tunnel hint.
- `--report`, `--json`, `--demo` CLI modes.
- Extras hooks in `~/.config/vpnglance/extras.d`.
- `PUBLIC_IP_LOOKUP=0` for a fully offline mode.
