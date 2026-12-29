#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
task_theos="${THEOS:-$PWD/.toolchains/theos}"
task_clang="$task_theos/toolchain/linux/iphone/bin/clang++"
task_sdk=$(find "$task_theos/sdks" -maxdepth 1 -type d -name 'iPhoneOS*.sdk' | sort -V | tail -n 1)
test -x "$task_clang"
test -n "$task_sdk"
task_generated=$(mktemp /tmp/tandy-clock-logos.XXXXXX.mm)
trap 'rm -f "$task_generated"' EXIT
"$task_theos/bin/logos.pl" clock/Tweak.xm > "$task_generated"
for task_arch in arm64 arm64e; do
    "$task_clang" -target "$task_arch-apple-ios18.0" -isysroot "$task_sdk" \
        -fobjc-arc -fsyntax-only -Wall -Wextra -Werror \
        -I "$task_theos/vendor/include" -F "$task_theos/vendor/lib" -I clock clock/TandyClock.mm "$task_generated"
    printf 'PASS: Objective-C++ and Logos source check (%s)\n' "$task_arch"
done
printf 'Source check only. This does not link, package, install or verify runtime compatibility.\n'
