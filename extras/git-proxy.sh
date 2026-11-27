#!/bin/bash
# vpnglance extra: show whether git uses a proxy for some hosts.
# Install: copy to ~/.config/vpnglance/extras.d/50-git-proxy.sh
#
# An extra prints SwiftBar menu lines. vpnglance adds a separator above them, strips the
# "| ..." parameters in --report mode, and reads two optional special lines:
#   VPNGLANCE_STATE=split|proxy|vpn   raise the menu bar state (never lowers it)
#   VPNGLANCE_NOTE=text               appended to the split verdict
# Environment you can read: VPNGLANCE_MODE (bar|report|json), VPNGLANCE_STATE, VPNGLANCE_SOURCE,
# VPNGLANCE_DEFAULT_IF, VPNGLANCE_EXIT_IPV4, VPNGLANCE_EXIT_IPV6, VPNGLANCE_SELF.

HOSTS=${GIT_PROXY_HOSTS:-"github.com gitlab.com"}
# Set to 1 to show Split in the menu bar when git sends any of these hosts through a proxy.
HINT=${GIT_PROXY_HINT:-0}

command -v git >/dev/null || exit 0
echo "Git proxy | size=11 color=#8E8E93,#8E8E93"
proxied=0
for h in $HOSTS; do
  p=$(git config --global --get-urlmatch http.proxy "https://$h" 2>/dev/null)
  if [ -n "$p" ]; then
    proxied=1
    echo "$h → $p | font=Menlo size=12 sfimage=arrow.triangle.branch"
  else
    echo "$h → direct | font=Menlo size=12 sfimage=arrow.right color=#8E8E93,#8E8E93"
  fi
done
[ "$HINT" = 1 ] && [ $proxied = 1 ] && echo "VPNGLANCE_STATE=split" && echo "VPNGLANCE_NOTE=git uses a proxy"
exit 0
