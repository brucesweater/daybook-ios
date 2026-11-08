#!/bin/zsh
# iPad landscape screenshots. Only a UI test can rotate a simulator, so this runs DaybookUITests/testLandscapeLayouts
# in light, dark and the largest text, then copies its pictures to .artifacts/ as ipad-landscape-<mode>-<state>.png.
# Run a build for testing first (Tools/test.sh does one).
set -uo pipefail
ROOT="${0:A:h:h}"
SIM=6AEF6166-AC8D-401C-A802-8FF300C51C3D
TMP="$(mktemp -d)"

rm -f "$ROOT"/.artifacts/ipad-landscape-*.png
xcrun simctl boot "$SIM" 2>/dev/null
xcrun simctl bootstatus "$SIM" -b >/dev/null
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 --dataNetwork wifi >/dev/null 2>&1

for mode in light dark largest; do
  case $mode in
    dark)    APPEARANCE=dark;  SIZE=large ;;
    largest) APPEARANCE=light; SIZE=accessibility-extra-extra-extra-large ;;
    *)       APPEARANCE=light; SIZE=large ;;
  esac
  xcrun simctl ui "$SIM" appearance "$APPEARANCE" >/dev/null
  xcrun simctl ui "$SIM" content_size "$SIZE" >/dev/null

  RESULT="$TMP/$mode.xcresult"
  xcodebuild test-without-building -project "$ROOT/Daybook.xcodeproj" -scheme Daybook \
    -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath "$ROOT/.derived" \
    -parallel-testing-enabled NO -only-testing:DaybookUITests/DaybookUITests/testLandscapeLayouts \
    -resultBundlePath "$RESULT" >"$TMP/$mode.log" 2>&1
  grep -E "error:|Test Case .*(passed|failed)" "$TMP/$mode.log" | cut -c1-200 | head -10

  xcrun xcresulttool export attachments --path "$RESULT" --output-path "$TMP/$mode" >/dev/null
  python3 - "$TMP/$mode" "$ROOT/.artifacts" "$mode" <<'PY'
import json, shutil, sys
source, target, mode = sys.argv[1:]
for test in json.load(open(f"{source}/manifest.json")):
    for attachment in test.get("attachments", []):
        name = attachment["suggestedHumanReadableName"]
        if name.startswith("landscape-"):
            state = name.removeprefix("landscape-").split("_")[0].removesuffix(".png")
            shutil.copy(f"{source}/{attachment['exportedFileName']}", f"{target}/ipad-landscape-{mode}-{state}.png")
            print(f"ipad-landscape-{mode}-{state}.png")
PY
done

# The test runner saves pictures in the screen's native orientation. Turn them the way they're seen.
sips -r 270 "$ROOT"/.artifacts/ipad-landscape-*.png >/dev/null

xcrun simctl ui "$SIM" appearance light >/dev/null
xcrun simctl ui "$SIM" content_size large >/dev/null
rm -rf "$TMP"
