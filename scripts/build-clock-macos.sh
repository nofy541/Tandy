#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -s)" = Darwin
: "${THEOS:?Set THEOS to a complete Theos installation}"
task_sdk_version=$(xcrun --sdk iphoneos --show-sdk-version)
if test "$task_sdk_version" != 27.3; then
    printf 'Expected iPhoneOS SDK 27.3; got %s\n' "$task_sdk_version" >&2
    exit 1
fi
mkdir -p artifacts/clock
make -C clock package FINALPACKAGE=1 TARGET=iphone:clang:latest:27.3
cp clock/packages/*.deb artifacts/clock/
cp clock/.theos/obj/TandyClock.dylib artifacts/clock/
task_binary="$PWD/artifacts/clock/TandyClock.dylib"
xcrun lipo -archs "$task_binary" | tee artifacts/clock/architectures.txt
grep -q arm64e artifacts/clock/architectures.txt
xcrun vtool -arch arm64e -show-build "$task_binary" > artifacts/clock/load-commands.txt
codesign --verify --strict "$task_binary"
{
    xcodebuild -version
    printf 'iPhoneOS SDK: '
    xcrun --sdk iphoneos --show-sdk-version
    printf 'Deployment target: iOS 27.3\n'
    printf 'Theos commit: '
    git -C "$THEOS" rev-parse HEAD
    printf 'Runtime test on iPhone 17 Pro / iOS 27.3: NOT RUN\n'
    printf 'Stock iOS SpringBoard loading mechanism: NOT IMPLEMENTED\n'
    printf 'This is a system tweak module, not an IPA application.\n'
} > artifacts/clock/BUILD-INFO.txt
shasum -a 256 artifacts/clock/*.deb artifacts/clock/*.dylib > artifacts/clock/SHA256SUMS
