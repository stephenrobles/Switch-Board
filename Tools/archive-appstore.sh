#!/bin/zsh
# Archives the sandboxed Mac App Store build of Switch Board and uploads it to App Store Connect.
# Usage: Tools/archive-appstore.sh          (run only when Stephen asks for an upload)
#
# The "Switch Board App Store" target is the sandboxed build without Sparkle (APPSTORE condition).
# xcodebuild on this Mac cannot provision through Xcode's signed-in account, so the archive is built
# unsigned, ad-hoc signed with the App Store entitlements (App Sandbox), and exported with the
# App Store Connect API key, which handles signing and the upload. ASC_KEY_ID and ASC_ISSUER_ID name the
# key; they are not kept here because this repo is public.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ASC_KEY_ID:?Set ASC_KEY_ID}" "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID}"
AUTH=(-allowProvisioningUpdates -authenticationKeyPath "$HOME/.appstoreconnect/private_keys/AuthKey_$ASC_KEY_ID.p8"
  -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
ARCHIVE="build/archives/SwitchBoard.xcarchive"
mkdir -p build/archives
rm -rf "$ARCHIVE" build/upload

echo "== archive (sandboxed)"
xcodebuild -project "Switch Board.xcodeproj" -scheme "Switch Board App Store" -configuration Release -destination "generic/platform=macOS" \
  -archivePath "$ARCHIVE" -derivedDataPath build/dd-archive \
  CODE_SIGNING_ALLOWED=NO archive 2>&1 | grep -E "error:|ARCHIVE" | sort -u
codesign --force -s - --entitlements Config/SwitchBoard-AppStore.entitlements "$ARCHIVE/Products/Applications/Switch Board.app"

echo "== export and upload"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist Config/ExportOptions.plist \
  -exportPath build/upload "${AUTH[@]}" 2>&1 | grep -iE "error|EXPORT|Upload succeeded|failed|invalid" | sort -u
