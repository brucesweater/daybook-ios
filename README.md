# Daybook for iOS

A calendar and a to-do list, nothing else. The to-do list always shows how long each task has been waiting.

The website version lives at <https://brucesweater.github.io/daybook/>. The two products share one design and one file
format, but **they do not sync**. Moving data between them is a manual backup export and import.

| Calendar | To-Do | Calendar, dark | To-Do, dark |
|---|---|---|---|
| ![Calendar in light mode](Docs/screens/calendar-light.png) | ![To-Do in light mode](Docs/screens/todo-light.png) | ![Calendar in dark mode](Docs/screens/calendar-dark.png) | ![To-Do in dark mode](Docs/screens/todo-dark.png) |

![iPad: Calendar and To-Do side by side](Docs/screens/ipad-light.png)

Screenshots from the `Daybook iPhone` and `Daybook iPad` simulators on iOS 26.5, with the status bar set to 9:41 and the
fictional data of `-demo YES`.

## Run it

Open `Daybook.xcodeproj` and run the `Daybook` scheme, or use the scripts. They filter xcodebuild's output, and apart
from `install-device.sh` they only touch the three dedicated simulators (`Daybook iPhone`, `Daybook SE`, `Daybook iPad`).

```sh
Tools/run.sh                          # build, install and launch on Daybook iPhone
Tools/run.sh se -demo YES -tab todo   # another simulator, with launch arguments
Tools/test.sh                         # unit and UI tests
Tools/test.sh unit                    # unit tests only
Tools/test.sh ui ipad                 # UI tests on another simulator
Tools/shot.sh iphone name -demo YES   # one screenshot into .artifacts/
Tools/screenshots.sh                  # the full screenshot matrix into .artifacts/
Tools/landscape-shots.sh              # iPad landscape, which takes a UI test to rotate the simulator
Tools/install-device.sh               # a Release build onto a connected iPhone or iPad, then opens it
```

Requirements: Xcode 26, iOS 17.0 or later. There are no packages. Signing is automatic with team `V285DXY77R`.

Tested on: iOS 26.5 simulators only (`Daybook iPhone`, an iPhone 17 Pro; `Daybook SE`, an iPhone SE; `Daybook iPad`, an
iPad Air 11-inch), with Xcode 26.6. The last runs, on November 2, 2026, passed all 161 unit tests and 43 UI tests on each
of them; the three iPad-only UI tests skip on the phones. It has never run on a physical device, or on iOS 17 or 18,
where the material fallbacks for Liquid Glass compile but haven't been seen.

## Debug launch arguments

Compiled only in DEBUG. A release build ignores all of them.

| Argument | What it does |
|---|---|
| `-reset YES` | Empties all data before launch |
| `-demo YES` | Replaces the data with believable fictional data, relative to now |
| `-messy YES` | Replaces the data with the stress case: long titles, 40 open tasks, six events today (one began the night before), a 13-item Completed |
| `-tab calendar\|todo` | Starts on that tab (iPhone) |
| `-day YYYY-MM-DD` | Starts with that day selected and its month on screen |
| `-sheet newEvent\|editEvent\|editTask` | Opens that editor sheet on launch |
| `-expandCompleted YES` | Starts with the Completed section expanded |
| `-focusAddTask YES` | Starts with the keyboard up on `Add a task` |
| `-toast event\|task\|cleared` | Really deletes something on launch, so the undo toast shows |
| `-toastSeconds N` | Keeps toasts up for N seconds instead of 5, for screenshots and slow machines |
| `-settleSeconds N` | Keeps a checked-off row in place for N seconds instead of 0.9 |
| `-checkFirst YES` | Checks off the oldest open task on launch. With `-settleSeconds 600` it stays in the moment before it moves |
| `-allDone YES` | Checks off every open task on launch, for `All done` |
| `-alert importConfirm\|importBad` | Shows that backup alert on launch |
| `-corruptStore YES` | Writes a damaged store before launch, to see how that's handled |
| `-importFile /path/to.json` | Feeds a file to the import flow, as if picked in the Files sheet |
| `-markReady /path` | Creates that file once the app has drawn. `Tools/shot.sh` waits on it |

The system's own arguments work too, and are the way to check other locales:
`-AppleLocale en_GB` gives a Monday-first week and a 24-hour clock, and `-AppleLocale th_TH@calendar=buddhist` proves the
app keeps its dates Gregorian.

The Settings switch for 24-hour time can't be set with a launch argument. Set what it sets, then remove it afterwards:

```sh
xcrun simctl spawn <id> defaults write -g AppleICUForce24HourTime -bool true
xcrun simctl spawn <id> defaults delete -g AppleICUForce24HourTime
```

Text size and appearance are simulator settings:

```sh
xcrun simctl ui <id> appearance dark
xcrun simctl ui <id> content_size accessibility-extra-extra-extra-large
```

## How it's put together

```
Daybook/
  Model/      Pure logic with no UI: CalendarDay, WallClock, Timestamp, CalendarEvent and Agenda, TodoTask,
              DaybookFile (the shared format), MonthGrid, Wording, EventDraft
  Store/      DaybookStore (@Observable @MainActor, injectable file URL and clock), CalendarNavigator, Presentation,
              LaunchOptions, DemoData
  Views/      Calendar/, Todo/, Shared/
DaybookTests/    Unit tests. Fixtures/ holds the shared fixture and two real backups: web-export.json (from the website)
                 and ios-export.json (from this app), which the website's tests load too
DaybookUITests/  The real flows through XCUITest
SPEC.md          The product and design contract, shared with the website
```

A few decisions worth knowing about:

- **Events are wall-clock and tasks are instants.** An event has days and minutes with no `Date` anywhere, so 3 PM stays
  3 PM in any time zone. A task has real timestamps, so "assigned 3 days ago" means real elapsed time.
- **Day arithmetic is integer maths** in `CalendarDay`, so daylight saving can't touch it. Event editors run their
  `DatePicker`s in UTC (see `WallClock`), so 2:30 AM can still be chosen on the night the clocks go forward.
- **Month and weekday names are fixed English tables.** The app ships in English only, and a table can't turn 2026 into
  2569 on a device set to the Buddhist calendar. The first weekday and the 12/24-hour choice still follow the user's locale.
- **Timestamps have a hand-written parser and writer** in `Timestamp`. Swift's stock `.iso8601` rejects JavaScript's `.000Z`.
  It accepts only the instants the format can write back, 0001-01-01T00:00:00.000Z to 9998-12-31T23:59:59.999Z, the
  same as the website, so a backup can't bring in a date that would make the saved file unreadable.
- **Every change saves immediately**, as an atomic write to `Application Support/Daybook/daybook.json`. The store first
  reads back the bytes it is about to write and keeps the old file if they don't decode. A damaged file is moved to
  `daybook.corrupt.json` (then `daybook.corrupt.2.json` and so on), never overwritten, and the app says so once. If it can't
  be moved, it is left exactly where it is, saving stops, and the notice says that changes can't be saved.
- **The editors keep to the days the pager shows**, 1900 to 2199, widened to take in an imported event that lies
  outside them. Their date pickers use Gregorian dates with the user's own first weekday, like the grid.
- **What's open on screen lives above the layouts**, in `Presentation`: the editor sheets, the backup flow, Completed's
  open state and a task still being typed. An iPad window that switches between tabs and side by side rebuilds both
  screens, and an open editor keeps what was typed into it.
- **One window.** The app has one store and one navigator, so the Info.plist turns multiple scenes off.
- **The undo toast lasts 5 seconds**, or three times as long (at least 15 seconds) while VoiceOver is running, so there's
  time to find Undo after hearing what was deleted.
- **Interface copy uses the typographic apostrophe** (couldn’t, isn’t, can’t), as the website does.
- **A backup moves both ways, and that is tested with real files.** `InteropTests` imports a backup the website exported
  through its own interface, item by item, and checks that this app's export still matches the sample the website's tests
  import. Both products take exactly the same files: UTF-8 only, and no string holding half an emoji. Both also order a
  day's events alike: same-time events by title in English, ignoring case, accents and width (`Agenda.compareTitles`),
  never by the device's language.
- **Colours are asset-catalog tokens** except `label`, which uses `.primary`. The system's secondary greys are lighter than
  the spec's and don't pass WCAG AA at small sizes.
- **Liquid Glass comes from the native components** on iOS 26. The one custom surface, used by the add-task bar and the undo
  toast, uses `glassEffect` behind `#available` with a material fallback.
- **The iPad's To-Do pane draws its own title.** A navigation bar that doesn't start at the window's edge gives its large
  title no margin, so the system's would hug the divider. Once the list scrolls that title away, the bar shows a small
  `To-Do`, so the pane always says what it is. On iPhone the title is the native one.
- **The add-task bar uses `safeAreaBar` on iOS 26** (`safeAreaInset`, which the spec names, before that), so rows soften
  as they pass under it, as they do under the system's bars. A task added with the keyboard up is scrolled into sight
  once its insert animation has finished: any earlier, the list scrolls to an estimate and leaves it under the keyboard.
- **The grid's size comes from the window, not the room left over**, so a keyboard opening in the To-Do pane can't make the
  month next to it jump. The grid's numerals stop growing at the `xLarge` text size. The lists never stop.
- **At the largest text size** the date pills stop one step short, because the system's pills can't shrink or wrap and a long
  date would run out of its row on a small phone. The Completed header and the undo toast stack instead of breaking words.
- **Two things left as they are.** On iPhone, after expanding Completed and tapping Clear, the large title can stay small
  until the list is dragged: UIKit only brings it back when a drag pulls the list past its top, and there's no public way
  to do that. And VoiceOver focus doesn't jump to the toast's Undo, which would cut off the announcement and take focus
  from the list; the toast waits longer instead.

## Testing notes

- Pass `-parallel-testing-enabled NO` and use only the dedicated simulators, because other simulators on this Mac belong
  to other work. `Tools/test.sh` does both, and resets the simulator's text size and appearance first: the flows expect
  things to fit where they normally do, and a screenshot session can leave huge text behind.
- Never read a raw xcodebuild log. `Tools/test.sh` keeps the full log in `.artifacts/` and prints only what matters.
- A failed UI test keeps a picture of the screen in its result bundle, under `.artifacts/`. Pull it out with
  `xcrun xcresulttool export attachments --path <bundle> --output-path <folder>`.
- `AccessibilityAuditTests` runs Apple's audit on every screen. What it excuses, and why, is written down in that file.
  Its Dynamic Type check is left out because it gave different answers on each run. A UI test measures real elements at
  the largest text size instead, and `DesignTokenTests` holds the colours to WCAG AA.
- To run the app at a text size without changing the simulator's setting, pass
  `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`.
- The project sets `LM_SKIP_METADATA_EXTRACTION`. The app has no App Intents, and otherwise a build tool prints a line
  containing `warning:` on every build, which would hide a real one in a filtered log.
- The app makes no sound.
- To make a new `Fixtures/ios-export.json` after changing the format, run the unit tests with
  `TEST_RUNNER_DAYBOOK_WRITE_IOS_EXPORT=/some/path/ios-export.json` in front of `xcodebuild test`, then copy the file to
  `Fixtures/` and to `~/daybook-web/test/fixtures/`. `Fixtures/web-export.json` comes from `node test/make-web-export.mjs`
  in `~/daybook-web`. Each pair of copies stays identical.
- A passing test doesn't prove it's beautiful. Look at the screenshots.

## License

The code is under the [GNU GPL v3](LICENSE). The app's name and icon aren't part of that license.
