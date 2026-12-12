#!/usr/bin/env bash
#
# Build DeepSeek-Harness.ipa on macOS.
#
# Requirements:
#   - Xcode (with the iOS SDK)
#   - XcodeGen:  brew install xcodegen
#
# Usage:
#   ./build_ipa.sh              # unsigned .ipa (sideload with Sideloadly/esign, or re-sign)
#   TEAM=ABCDE12345 ./build_ipa.sh   # sign with your Apple dev team
#
set -euo pipefail
cd "$(dirname "$0")"

echo "==> Generating Xcode project with XcodeGen"
xcodegen generate

SIGN_ARGS=()
if [ -n "${TEAM:-}" ]; then
  echo "==> Code signing with development team: $TEAM"
  SIGN_ARGS=(DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic)
else
  echo "==> Building unsigned (set TEAM=<id> to sign)"
  SIGN_ARGS=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_IDENTITY="")
fi

echo "==> Building (Release, device)"
xcodebuild \
  -project DeepHarness.xcodeproj \
  -scheme DeepHarness \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  -destination 'generic/platform=iOS' \
  "${SIGN_ARGS[@]}" \
  build

APP="$(find build -type d -name 'DeepHarness.app' -path '*Release-iphoneos*' | head -1)"
if [ -z "$APP" ]; then
  echo "ERROR: could not locate the built .app" >&2
  exit 1
fi
echo "==> Found app: $APP"

echo "==> Packaging DeepSeek-Harness.ipa"
rm -rf Payload DeepSeek-Harness.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qr DeepSeek-Harness.ipa Payload

echo
echo "Done: $(pwd)/DeepSeek-Harness.ipa"
if [ -z "${TEAM:-}" ]; then
  echo "This IPA is unsigned. Sideload it with Sideloadly/AltStore/esign,"
  echo "or re-run with TEAM=<your team id> to produce a signed IPA."
fi