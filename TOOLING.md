# TOOLING.md

This branch, `dev-tools`, is `master` plus what testing and debugging need. Change the tweak on `master`, then bring it here:

```
git switch dev-tools && git merge master
```

Never merge this branch into `master`, and never release a package built with one of the flags below. Without a flag, a
build from here behaves like one from `master`. Only change here what these files and flags hold:

| What | Where |
|------|-------|
| Notes for coding agents | `AGENTS.md` |
| Effect tests | `tests/`, `make test` |
| Harness that drives SpringBoard, `CYLINDER_SIMJECT=1` | `tweak/CylinderSimHarness.m`, `CYLINDER_SIMJECT` blocks |
| Simulator build | `scripts/run-simject.sh`, `make simject`, `TARGET_OS_SIMULATOR` blocks |
| Debug log, `CYLINDER_DEBUG=1` | `tweak/CylinderDebug.h`, `tweak/CylinderDebug.m`, `CylinderDebugLog` calls |

## Effect tests

```
make test                 # every effect alone and in pairs, in a few seconds
tests/run.sh bench        # what each effect costs per frame
```

They drive the real Lua code against a stand-in page in an iPhone simulator, which need not be booted. They need only
Xcode. An effect fails when it raises an error, leaves a position that is not a number, or keeps an icon from returning
to its place. Broken settings entries and wrong calls from a script must not crash either.

## Debug log

`make package CYLINDER_DEBUG=1` logs what Cylinder and SpringBoard do to `/var/mobile/Library/Logs/Cylinder/debug.log`, for
a user who reports a problem. Never benchmark or release such a build: the logging costs more per frame than the effects.
Leave `CYLINDER_DEBUG_VERSION` alone.

## Harness

`CYLINDER_SIMJECT=1` builds in `tweak/CylinderSimHarness.m`, which drives SpringBoard on command. It works in the
simulator, in Carryseed and on a device. Write the command as a property list:

- On a device or Carryseed, copy it to `/var/mobile/Library/Cylinder/.harness.plist`. It runs at once and is deleted;
  answers go to `harness.log` and pictures to `shots` next to it.
- In the simulator, write `~/Library/Cylinder/.harness.plist` inside the simulator's data directory, then run
  `xcrun simctl spawn <udid> notifyutil -p com.ryannair05.cylinder.harness`. Answers go to the log.

Commands (`command` = ...):

- `pose` (`page`, `fraction`, `name`): holds one scroll position, writes a picture and a JSON dump of every page and icon
  layer, and logs each visible page with its transform and how many layers draw antialiased edges. Compare Reborn and
  Remade dumps for effect parity.
- `bench` (`frames`, `sweeps`, `flush`, `cycles`): runs scroll frames through SpringBoard and logs the mean, the worst and
  the first. The first builds the next page's icons if they are missing. More than about 2000 `frames` move the page by
  less than a pixel, which SpringBoard skips; raise `sweeps` instead. `flush = 1` includes the Core Animation commit, and
  `cycles` averages starting and ending a session.
- `launch` (`page`, `index`): taps an icon to open its app.
- `homeScroll` (`delayMs`, `fraction`, `durationMs`, `holdMs`): presses Home, then drags the Home Screen while the app zooms
  back into its icon. `noHandoff = 1` turns the steering off for comparison, here and for folders.
- `folderClose` (`page`, `index`, `openMs`, `delayMs`, plus `homeScroll`'s keys): opens a folder, closes it and drags the Home
  Screen meanwhile.
- `flyInScroll` (`lockMs`, `delayMs`, `modelMs`, plus the scroll keys): shows the Lock Screen, dismisses it and drags the Home
  Screen during the fly-in. On a device with a passcode, icons only fly in after a real unlock.
- `slow` (`factor`): slows UIKit's animations. `page`, `state`, `order`, `geom`, `coords` log or change the layout.

Any command takes `shots` (times in ms, comma-separated, for pictures), `traceMs` (the flight's position on every frame)
and `commitMs` (the state of every Core Animation commit, which shows a flash of an unanimated page).

Judge a flight by its pictures: the render server places it, so the positions that `traceMs` logs are not where it is
drawn. Taking a picture stops the main thread for half a second.

Programmatic `setContentOffset:` is reset by SpringBoard unless BaseBoard believes a drag is in progress, so the
harness reports `isDragging` and `isTracking` for the scroll view it drives.

## Simulator (simject)

- `make simject` (`scripts/run-simject.sh`) builds and installs everything; set `SIMULATOR_UDID` to pick a device. Keep
  device builds working.
- By hand: `TARGET=simulator:clang::12.0 ARCHS=arm64` on Apple silicon (Remade's Swift code needs
  `TARGET=simulator:clang::14.0`), `TARGET=simulator:clang::7.0 ARCHS=x86_64` on Intel. Install the dylib and its filter
  plist to `/opt/simject`, sign the copy ad hoc, and run `resim -i <simulator-UDID>` after every installation.
- The log prefix `[CylinderSimject]` shows that it was injected.
- Never remove `/opt/simject/simject.dylib` or `/opt/simject/simject.plist`. Don't run first-time simject installation
  scripts, modify Xcode runtimes, use sudo, or modify Theos vendor files without explicit approval.
