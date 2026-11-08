#!/bin/zsh
# Builds a Release copy, installs it on a connected iPhone or iPad, and opens it.
#
#   Tools/install-device.sh                       the first connected device
#   DEVICE=<identifier> Tools/install-device.sh   a particular one, from xcrun devicectl list devices
#
# A Release build ignores the debug launch arguments, so the app always starts with the device's own data.
set -uo pipefail
ROOT="${0:A:h:h}"
DEVICE=${DEVICE:-$(xcrun devicectl list devices 2>/dev/null | awk '/ connected / { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{4}-/) { print $i; exit } }')}
if [[ -z "$DEVICE" ]]; then
  echo "No connected device found. Plug it in or put it on the same Wi-Fi, unlock it, and try again."
  exit 1
fi

mkdir -p "$ROOT/.artifacts"
LOG="$ROOT/.artifacts/install-device.log"
xcodebuild -project "$ROOT/Daybook.xcodeproj" -scheme Daybook -configuration Release \
  -destination "generic/platform=iOS" -derivedDataPath "$ROOT/.derived-device" -allowProvisioningUpdates build >"$LOG" 2>&1
STATUS=$?
grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" "$LOG" | sed "s|$ROOT/||" | sort -u | cut -c1-400 | head -30
(( STATUS == 0 )) || exit $STATUS

xcrun devicectl device install app --device "$DEVICE" "$ROOT/.derived-device/Build/Products/Release-iphoneos/Daybook.app" 2>&1 | tail -3
(( ${pipestatus[1]} == 0 )) || exit 1
if xcrun devicectl device process launch --device "$DEVICE" com.brucegao.daybook >/dev/null 2>&1; then
  echo "Daybook is open on the device."
else
  echo "Installed. Unlock the device to open Daybook."
fi
