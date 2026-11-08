#!/bin/zsh
# Launches the installed app on a dedicated simulator with launch arguments, waits until the screen has
# settled and takes one screenshot. Nothing is built here; run Tools/run.sh or a build first.
#
#   Tools/shot.sh <iphone|se|ipad> <name> [launch args…]
#   APPEARANCE=dark SIZE=extra-extra-extra-large Tools/shot.sh iphone cal-dark -demo YES
#
# "Settled" means the app has reported that it drew (-markReady) and then two screenshots in a row came out
# identical, so a busy Mac doesn't produce pictures of the Home Screen. WAIT sets the seconds to give a sheet or
# keyboard to arrive first.
# Screenshots land in .artifacts/, which git ignores.
set -uo pipefail
ROOT="${0:A:h:h}"
case "$1" in
  iphone) SIM=BCE01784-BF40-4AFF-8C6C-70793B6469DC ;;
  se)     SIM=EBFF4441-D2EC-48BE-954D-3BFAEECCA495 ;;
  ipad)   SIM=6AEF6166-AC8D-401C-A802-8FF300C51C3D ;;
  *)      echo "First argument must be iphone, se or ipad."; exit 2 ;;
esac
DEVICE="$1"; NAME="$2"; shift 2

xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 --dataNetwork wifi >/dev/null 2>&1
xcrun simctl ui "$SIM" appearance "${APPEARANCE:-light}" >/dev/null
xcrun simctl ui "$SIM" content_size "${SIZE:-large}" >/dev/null
xcrun simctl terminate "$SIM" com.brucegao.daybook >/dev/null 2>&1

mkdir -p "$ROOT/.artifacts"
OUT="$ROOT/.artifacts/$DEVICE-$NAME.png"
TMP="$(mktemp -d)"
xcrun simctl launch "$SIM" com.brucegao.daybook -markReady "$TMP/ready" "$@" >/dev/null
for attempt in {1..300}; do
  [[ -e "$TMP/ready" ]] && break
  sleep 0.5
done
sleep "${WAIT:-1}"
xcrun simctl io "$SIM" screenshot "$TMP/a.png" >/dev/null 2>&1
for attempt in {1..12}; do
  sleep 1
  xcrun simctl io "$SIM" screenshot "$TMP/b.png" >/dev/null 2>&1
  cmp -s "$TMP/a.png" "$TMP/b.png" && break
  mv "$TMP/b.png" "$TMP/a.png"
done
mv "$TMP/b.png" "$OUT" 2>/dev/null || mv "$TMP/a.png" "$OUT"
rm -rf "$TMP"
echo "$OUT"
