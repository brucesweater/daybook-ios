#!/bin/zsh
# Builds Daybook, installs it on a dedicated simulator and launches it. Build output is filtered.
#
#   Tools/run.sh                         Daybook iPhone
#   Tools/run.sh se -demo YES -tab todo  Daybook SE, with launch arguments (see README.md)
#   Tools/run.sh ipad -demo YES          Daybook iPad
set -uo pipefail
ROOT="${0:A:h:h}"

case "${1:-iphone}" in
  iphone) SIM=BCE01784-BF40-4AFF-8C6C-70793B6469DC ;;
  se)     SIM=EBFF4441-D2EC-48BE-954D-3BFAEECCA495 ;;
  ipad)   SIM=6AEF6166-AC8D-401C-A802-8FF300C51C3D ;;
  *)      echo "First argument must be iphone, se or ipad."; exit 2 ;;
esac
[[ $# -gt 0 ]] && shift

LOG="$(mktemp -t daybook-build)"
xcodebuild -project "$ROOT/Daybook.xcodeproj" -scheme Daybook \
  -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath "$ROOT/.derived" build >"$LOG" 2>&1
STATUS=$?
grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" "$LOG" | sort -u | head -40
rm -f "$LOG"
[[ $STATUS -eq 0 ]] || exit $STATUS

xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl install "$SIM" "$ROOT/.derived/Build/Products/Debug-iphonesimulator/Daybook.app"
xcrun simctl terminate "$SIM" com.brucegao.daybook >/dev/null 2>&1
xcrun simctl launch "$SIM" com.brucegao.daybook "$@"
