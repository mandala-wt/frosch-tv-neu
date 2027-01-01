#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ ! -d FroschTV.xcodeproj ]]; then
  xcodegen generate
fi

DERIVED="$ROOT/build"
DIST="$ROOT/dist"
rm -rf "$DERIVED" "$DIST"
mkdir -p "$DIST"

xcodebuild \
  -project FroschTV.xcodeproj \
  -scheme FroschTV \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

APP_PATH="$(find "$DERIVED" -type d -name 'FroschTV.app' -path '*Release-iphoneos*' | head -n 1)"
if [[ -z "${APP_PATH}" || ! -d "${APP_PATH}" ]]; then
  echo "FroschTV.app wurde nicht gefunden" >&2
  exit 1
fi

SHORT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${APP_PATH}/Info.plist")"
IPA_NAME="FroschTV-${SHORT}-unsigned.ipa"
mkdir -p "${DIST}/Payload"
cp -R "${APP_PATH}" "${DIST}/Payload/FroschTV.app"
rm -rf "${DIST}/Payload/FroschTV.app/_CodeSignature"
rm -f "${DIST}/Payload/FroschTV.app/embedded.mobileprovision"
(
  cd "${DIST}"
  zip -qry "${IPA_NAME}" Payload
)
echo "IPA geschrieben: ${DIST}/${IPA_NAME}"
