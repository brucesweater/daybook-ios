#!/bin/zsh
# Takes the full screenshot matrix with xcrun simctl. Build first (Tools/run.sh or Tools/test.sh): this only
# installs what is already in .derived and launches it. Shots land in .artifacts/.
# iPad landscape takes a UI test to rotate the device, so it has its own script: Tools/landscape-shots.sh.
#
#   Tools/screenshots.sh              everything, on all three simulators
#   Tools/screenshots.sh iphone       one simulator
#   Tools/screenshots.sh se ipad      some simulators
set -uo pipefail
ROOT="${0:A:h:h}"
DEVICES=("$@")
[[ ${#DEVICES[@]} -eq 0 ]] && DEVICES=(iphone se ipad)
APP="$ROOT/.derived/Build/Products/Debug-iphonesimulator/Daybook.app"
SHOT="$ROOT/Tools/shot.sh"
LARGEST=accessibility-extra-extra-extra-large

sim() {
  case "$1" in
    iphone) echo BCE01784-BF40-4AFF-8C6C-70793B6469DC ;;
    se)     echo EBFF4441-D2EC-48BE-954D-3BFAEECCA495 ;;
    ipad)   echo 6AEF6166-AC8D-401C-A802-8FF300C51C3D ;;
  esac
}

for d in $DEVICES; do
  xcrun simctl boot "$(sim $d)" 2>/dev/null
  xcrun simctl bootstatus "$(sim $d)" -b >/dev/null
  xcrun simctl install "$(sim $d)" "$APP"
  for mode in light dark; do
    export APPEARANCE=$mode
    export SIZE=large
    "$SHOT" $d calendar-$mode -demo YES -tab calendar
    "$SHOT" $d todo-$mode -demo YES -tab todo
    "$SHOT" $d completed-$mode -demo YES -tab todo -expandCompleted YES
    "$SHOT" $d empty-calendar-$mode -reset YES -tab calendar
    "$SHOT" $d empty-todo-$mode -reset YES -tab todo
    WAIT=5 "$SHOT" $d event-new-$mode -demo YES -tab calendar -sheet newEvent
    WAIT=3 "$SHOT" $d event-edit-$mode -demo YES -tab calendar -sheet editEvent
    WAIT=3 "$SHOT" $d task-edit-$mode -demo YES -tab todo -sheet editTask
    WAIT=5 "$SHOT" $d keyboard-$mode -demo YES -tab todo -focusAddTask YES
    WAIT=3 "$SHOT" $d toast-todo-$mode -demo YES -tab todo -toast task -toastSeconds 120
    WAIT=3 "$SHOT" $d toast-calendar-$mode -demo YES -tab calendar -toast event -toastSeconds 120
    "$SHOT" $d selected-$mode -demo YES -tab calendar -day "$(date -v+4d +%F)"
    "$SHOT" $d messy-calendar-$mode -messy YES -tab calendar
    "$SHOT" $d messy-todo-$mode -messy YES -tab todo
    SIZE=$LARGEST "$SHOT" $d largest-calendar-$mode -demo YES -tab calendar
    SIZE=$LARGEST "$SHOT" $d largest-todo-$mode -demo YES -tab todo
  done
  export APPEARANCE=light SIZE=large
  SIZE=extra-extra-extra-large "$SHOT" $d xxxl-calendar -demo YES -tab calendar
  SIZE=extra-extra-extra-large "$SHOT" $d xxxl-todo -demo YES -tab todo
  SIZE=$LARGEST WAIT=3 "$SHOT" $d largest-event-edit -demo YES -tab calendar -sheet editEvent
  SIZE=$LARGEST WAIT=3 "$SHOT" $d largest-task-edit -demo YES -tab todo -sheet editTask
  SIZE=$LARGEST "$SHOT" $d largest-completed -demo YES -tab todo -expandCompleted YES
  SIZE=$LARGEST "$SHOT" $d largest-empty-calendar -reset YES -tab calendar
  SIZE=$LARGEST "$SHOT" $d largest-empty-todo -reset YES -tab todo
  SIZE=$LARGEST WAIT=3 "$SHOT" $d largest-keyboard -reset YES -tab todo -focusAddTask YES
  SIZE=$LARGEST WAIT=3 "$SHOT" $d largest-toast -demo YES -tab todo -toast cleared -toastSeconds 120
  "$SHOT" $d far-month -demo YES -tab calendar -day 2041-06-15
  WAIT=3 "$SHOT" $d checked -demo YES -tab todo -checkFirst YES -settleSeconds 600
  WAIT=3 "$SHOT" $d all-done -demo YES -tab todo -allDone YES
  "$SHOT" $d monday-24h -demo YES -tab calendar -AppleLocale en_GB
  "$SHOT" $d buddhist -demo YES -tab calendar -AppleLocale 'th_TH@calendar=buddhist'
  WAIT=3 "$SHOT" $d alert-import -demo YES -tab todo -alert importConfirm
  WAIT=3 "$SHOT" $d alert-bad -demo YES -tab todo -alert importBad
  WAIT=3 "$SHOT" $d alert-corrupt -corruptStore YES -tab calendar
  xcrun simctl ui "$(sim $d)" content_size large >/dev/null
  xcrun simctl ui "$(sim $d)" appearance light >/dev/null
done
