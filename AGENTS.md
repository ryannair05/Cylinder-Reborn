# AGENTS.md

Read `../AGENTS.md` first: it covers Carryseed (real iOS 27 on this Mac), Theos, Logos and Hopper for every tweak. This
file holds what is specific to Cylinder Reborn.

Cylinder Reborn animates Home Screen icons as you swipe between pages. It continues the classic tweaks Cylinder and
Barrel.

- More than 60 effects, each a Lua script installed to `/Library/Cylinder`, so users can write their own.
  `scripts/EXAMPLE.lua` documents what scripts can use.
- iOS 11 and later: rootless packages for iOS 15+, rootful packages (`ROOTFUL=1`) for iOS 11-14.
- Cylinder Remade (`../Cylinder-Remade`) is the Swift port for iOS 14+, with the effects compiled in.

## Working rules

- Never push: no `git push`, no pull requests. Commits and branches stay local, and the user pushes.
- Never change the version in `control`.
- A check build that compiles and links but fails at codesigning has passed.
- `master` holds only the tweak. This file, the effect tests, the harness that drives SpringBoard, the simulator build and
  the debug log are on the branch `dev-tools`, which is `master` plus those; `TOOLING.md` explains them. Change the tweak
  on `master`, then merge `master` into `dev-tools` to test it. Never merge the other way.
- What scripts can call and read stays as it is: users have their own scripts.

## Build and test

```
make package              # rootless package, iOS 15+
make package ROOTFUL=1    # rootful package, iOS 11-14 (needs Xcode 11's toolchain, see Makefile)
```

| Where | iOS | How |
|-------|-----|-----|
| The user's iPhone XS | 15.1, rootless | `make package`, copy it over SSH, `dpkg -i`, respring |
| Carryseed | 27.2.1, real firmware | `make package`, then `carryseed tweak install file=...` |
| Simulator | 18.5, 26.4 | `make simject` on `dev-tools` |

Run `make test` on `dev-tools` after any change to an effect or to how scripts run: it tries every effect alone and in
pairs in a few seconds.

A fix that works on iOS 27 can still fail on iOS 15. Say which versions you checked. Nobody can run iOS 11-14, 16 or 17
here; for those, check that a method exists in the firmware, as MitsuhaSix's `docs/ios-compatibility.md` describes. The
methods in `tweak/tweak.h` were checked in 12.4.1, 13.0, 13.3.1, 14.2, 15.1, 16.5, 17.0, 18.1, 26.0.1 and 27.2.1, never in
iOS 11.

- A changed effect needs no build: copy the script to `/var/jb/Library/Cylinder/Author/` and choose it again in Settings.

| Path | Purpose |
|------|---------|
| `tweak/tweak.x` | The hooks |
| `tweak/CylinderPageCoordinator.m` | Starts and ends a swipe's session, runs the effect on the visible pages |
| `tweak/CylinderPageContext.m` | One page's icons: what the effect changed and how to undo it |
| `tweak/CylinderTransitionCoordinator.m` | Keeps a closing app or folder on its icon while the page moves |
| `tweak/luastuff.m`, `tweak/lua_UIView.m` | Loads and runs scripts; what they see as pages and icons |
| `settings/` | The Settings page |
| `lua/` | Lua 5.5 submodule, built as one file from `lua/onelua.c` |

## What SpringBoard does

- The App Library and Control Center are `SBFolderView`s too. Hooks on that class must leave them alone.
- From iOS 26, SpringBoard finds the icons on screen by converting rectangles through the page view, which effects
  tilt. While Cylinder is on, it must therefore keep whole pages built (`iconVisibilityHandling`).
- After an unlock, the icons fly in from a container inside the page that sorts them by depth.
- SpringBoard can change an icon while an effect is on it. Its value wins over the one Cylinder saved.