#!/usr/bin/env bash
# Builds tests/effects.m and runs it in an iPhone simulator, which need not be booted. `tests/run.sh bench` prints what each
# effect costs per frame instead. SIMULATOR_UDID picks the simulator.
set -euo pipefail
cd "$(dirname "$0")/.."

build="${TMPDIR:-/tmp}/cylinder-effects-test"
home="$build/home"
mkdir -p "$home/Library/Cylinder"
rsync -a --delete --exclude .DS_Store --exclude run-simject.sh scripts/ "$home/Library/Cylinder/"

compile=(xcrun --sdk iphonesimulator clang -target "$(uname -m)-apple-ios15.0-simulator" -DLUA_USE_IOS)
if [[ ! "$build/lua.o" -nt lua/lua.h ]]; then
    "${compile[@]}" -O2 -DMAKE_LIB -c lua/onelua.c -o "$build/lua.o"
fi
"${compile[@]}" -Os -fobjc-arc -Wall -Wno-deprecated-declarations -DCYLINDER_SIMJECT=1 \
    tests/effects.m tweak/CylinderPageContext.m tweak/lua_UIView.m "$build/lua.o" \
    -framework UIKit -framework QuartzCore -framework CoreGraphics -framework Foundation -o "$build/effects"

udid="${SIMULATOR_UDID:-$(xcrun simctl list devices available | sed -nE 's/^ +iPhone.*\(([0-9A-F-]{36})\).*/\1/p' | head -1)}"
SIMCTL_CHILD_CFFIXED_USER_HOME="$home" xcrun simctl spawn --standalone "$udid" "$build/effects" "$@"
