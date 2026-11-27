#!/bin/bash
# Install vpnglance as a SwiftBar plugin.
set -e
cd "$(dirname "$0")"
SRC="$PWD/vpnglance.15s.sh"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/vpnglance"
LINK=0; YES=0; INTERVAL=15s; PLUGIN_DIR=""; CLI_DIR="$HOME/.local/bin"

usage() {
  cat <<'USAGE'
Usage: ./install.sh [options]
  --plugin-dir DIR   SwiftBar plugin folder (default: the one SwiftBar uses, or ~/SwiftBar)
  --interval 15s     refresh interval, encoded in the plugin file name
  --link             symlink the plugin to this checkout instead of copying it
  --cli-dir DIR      where to link the `vpnglance` command (default: ~/.local/bin)
  --yes              do not ask before installing SwiftBar with Homebrew
USAGE
}

while [ $# -gt 0 ]; do
  case $1 in
    --plugin-dir) PLUGIN_DIR=$2; shift ;;
    --interval) INTERVAL=$2; shift ;;
    --link) LINK=1 ;;
    --cli-dir) CLI_DIR=$2; shift ;;
    --yes|-y) YES=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

[ "$(uname)" = Darwin ] || { echo "vpnglance only runs on macOS." >&2; exit 1; }
case $INTERVAL in [0-9]*[smhd]) ;; *) echo "Bad --interval '$INTERVAL' (try 15s, 1m)" >&2; exit 2 ;; esac

if [ ! -d /Applications/SwiftBar.app ] && [ ! -d "$HOME/Applications/SwiftBar.app" ]; then
  if command -v brew >/dev/null; then
    ans=y
    if [ $YES = 0 ]; then printf 'SwiftBar is not installed. Install it with Homebrew (brew install --cask swiftbar)? [y/N] '; read -r ans; fi
    case $ans in [yY]*) brew install --cask swiftbar ;; *) echo "Skipping SwiftBar. Get it from https://swiftbar.app" ;; esac
  else
    echo "SwiftBar is not installed. Get it from https://swiftbar.app (or install Homebrew first)."
  fi
fi

if [ -z "$PLUGIN_DIR" ]; then
  PLUGIN_DIR=$(defaults read com.ameba.SwiftBar PluginDirectory 2>/dev/null || true)
  if [ -z "$PLUGIN_DIR" ]; then
    PLUGIN_DIR="$HOME/SwiftBar"
    defaults write com.ameba.SwiftBar PluginDirectory "$PLUGIN_DIR"
  fi
fi
mkdir -p "$PLUGIN_DIR"

for old in "$PLUGIN_DIR"/vpnglance.*.sh; do [ -e "$old" ] || [ -L "$old" ] && rm -f "$old"; done
DEST="$PLUGIN_DIR/vpnglance.$INTERVAL.sh"
if [ $LINK = 1 ]; then ln -s "$SRC" "$DEST"; else cp "$SRC" "$DEST"; chmod 755 "$DEST"; fi
echo "Plugin:  $DEST$([ $LINK = 1 ] && echo " -> $SRC")"

mkdir -p "$CONF_DIR/extras.d"
if [ ! -f "$CONF_DIR/config" ]; then cp config.example "$CONF_DIR/config"; echo "Config:  $CONF_DIR/config (new)"
else echo "Config:  $CONF_DIR/config (kept)"; fi
echo "Extras:  $CONF_DIR/extras.d/ (see extras/ for an example)"

if [ -d "$CLI_DIR" ]; then
  ln -sf "$DEST" "$CLI_DIR/vpnglance"
  echo "CLI:     $CLI_DIR/vpnglance"
else
  echo "CLI:     run $DEST --report (or link it into your PATH as 'vpnglance')"
fi

open -g "swiftbar://refreshallplugins" 2>/dev/null || true
echo "Done. Tip: run 'vpnglance --learn-home' once with your VPN off to enable home-ISP leak checks."
