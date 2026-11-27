#!/bin/bash
# Remove the vpnglance SwiftBar plugin. Keeps your config unless --purge is given.
PURGE=0; [ "${1:-}" = "--purge" ] && PURGE=1
PLUGIN_DIR=${PLUGIN_DIR:-$(defaults read com.ameba.SwiftBar PluginDirectory 2>/dev/null)}
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/vpnglance"
for f in "$PLUGIN_DIR"/vpnglance.*.sh; do
  { [ -e "$f" ] || [ -L "$f" ]; } && rm -f "$f" && echo "Removed $f"
done
for c in "$HOME/.local/bin/vpnglance" /usr/local/bin/vpnglance; do
  [ -L "$c" ] && rm -f "$c" && echo "Removed $c"
done
rm -rf "$HOME/Library/Caches/vpnglance"
if [ $PURGE = 1 ]; then rm -rf "$CONF_DIR" && echo "Removed $CONF_DIR"
else echo "Kept $CONF_DIR (use --purge to delete it)"; fi
open -g "swiftbar://refreshallplugins" 2>/dev/null || true
