#!/bin/zsh
# Renders the icon SVGs and writes them into the iOS asset catalog and (if present) the website.
set -euo pipefail
ICON="${0:A:h}"
ROOT="${ICON:h:h}"
WEB="${1:-$HOME/daybook-web/docs}"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

python3 "$ICON/generate-svgs.py"
swiftc -O "$ICON/flatten.swift" -o "$TMP/flatten" 2>/dev/null

render() { # svg, output png at 1024
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --window-size=1024,1024 --screenshot="$2" "file://$1" >/dev/null 2>&1
}

SET="$ROOT/Daybook/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$SET"
for v in light dark tinted; do
  render "$ICON/icon-$v.svg" "$TMP/$v.png"
  "$TMP/flatten" "$TMP/$v.png" "$SET/icon-$v.png" 1024
done

if [[ -d "$WEB" ]]; then
  mkdir -p "$WEB/icons"
  cp "$ICON/favicon.svg" "$WEB/icons/favicon.svg"
  for s in 180 192 512; do "$TMP/flatten" "$TMP/light.png" "$WEB/icons/icon-$s.png" "$s"; done
fi
