#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -s)" = Darwin
mkdir -p artifacts/app
cd native
xcodegen generate
xcodebuild -project Tandy.xcodeproj -scheme Tandy -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
task_app="$PWD/build/Build/Products/Release-iphoneos/Tandy.app"
test -f "$task_app/Tandy"
mkdir -p build/ipa/Payload
cp -R "$task_app" build/ipa/Payload/
(cd build/ipa && /usr/bin/zip -qr ../../../artifacts/app/Tandy-unsigned.ipa Payload)
{
    xcodebuild -version
    xcrun --sdk iphoneos --show-sdk-version
    printf 'Unsigned IPA; sign with your own certificate/provisioning profile.\n'
    printf 'PosterBoard installation is implemented; device verification is pending.\n'
    printf 'Clock loader on stock iOS 27.3 is NOT IMPLEMENTED.\n'
} > ../artifacts/app/BUILD-INFO.txt
shasum -a 256 ../artifacts/app/*.ipa > ../artifacts/app/SHA256SUMS
