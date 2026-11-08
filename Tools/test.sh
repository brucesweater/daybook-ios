#!/bin/zsh
# Runs the tests on a dedicated simulator with filtered output.
#
#   Tools/test.sh               unit and UI tests on Daybook iPhone
#   Tools/test.sh unit          unit tests only
#   Tools/test.sh ui            UI tests only
#   Tools/test.sh ui se         UI tests on Daybook SE (or ipad)
#
# The full log and the result bundle stay in .artifacts/ for when something needs a closer look.
set -uo pipefail
ROOT="${0:A:h:h}"
WHAT="${1:-all}"
case "${2:-iphone}" in
  iphone) SIM=BCE01784-BF40-4AFF-8C6C-70793B6469DC ;;
  se)     SIM=EBFF4441-D2EC-48BE-954D-3BFAEECCA495 ;;
  ipad)   SIM=6AEF6166-AC8D-401C-A802-8FF300C51C3D ;;
  *)      echo "Second argument must be iphone, se or ipad."; exit 2 ;;
esac
case "$WHAT" in
  all)  ONLY=() ;;
  unit) ONLY=(-only-testing:DaybookTests) ;;
  ui)   ONLY=(-only-testing:DaybookUITests) ;;
  *)    echo "First argument must be all, unit or ui."; exit 2 ;;
esac

mkdir -p "$ROOT/.artifacts"
LOG="$ROOT/.artifacts/test-$WHAT-${2:-iphone}.log"
RESULT="$ROOT/.artifacts/test-$WHAT-${2:-iphone}.xcresult"
rm -rf "$RESULT"

# Every run starts from the same settings. A screenshot session can leave huge text or dark mode behind, and the
# flows expect things to fit where they normally do.
xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl ui "$SIM" content_size large >/dev/null
xcrun simctl ui "$SIM" appearance light >/dev/null

# The app makes no sound, so tests are silent. Parallel testing would clone the simulator, which is off limits.
xcodebuild test -project "$ROOT/Daybook.xcodeproj" -scheme Daybook \
  -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath "$ROOT/.derived" \
  -parallel-testing-enabled NO -resultBundlePath "$RESULT" "${ONLY[@]}" >"$LOG" 2>&1
STATUS=$?

grep -E "error:|warning:|TEST (SUCCEEDED|FAILED)|BUILD (SUCCEEDED|FAILED)|Test Case .*failed|Executed [0-9]+ test" "$LOG" \
  | sort -u | cut -c1-400 | head -60
exit $STATUS
