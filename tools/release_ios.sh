#!/usr/bin/env bash
# Build a signed App Store .ipa and, with --upload, send it to App Store
# Connect (TestFlight). Ported from PickupStix3D's tools/release_ios.sh (minus
# its AdMob steps); each workaround is explained where it runs.
# They all edit generated files under build/ (gitignored) and are idempotent.
#
#   ./tools/release_ios.sh            build build/ios/export/GamblingBelowRockBottom.ipa
#   ./tools/release_ios.sh --upload   ...then validate and upload it
#
# ASC_APP_ID (the app's Apple ID, App Store Connect > App Information) must be
# set in tools/release.conf or the environment for the build number lookup.
#
# Needs Xcode, Godot's 4.8 export templates and the App Store Connect API key
# ($TOOLS/release.conf says where). Signing is automatic through that key:
# xcodebuild creates or refreshes certificates and profiles itself, so no
# Xcode account sign-in is needed. Automatic signing needs at least one device
# registered on the developer account, which this team already has.
#
# The marketing version is the preset's application/short_version. The build
# number is the next one App Store Connect has not seen, asked at build time.
set -euo pipefail

# The tools may build a project checked out elsewhere (tools/release.sh
# points PROJECT_DIR at a worktree of the release branch); by default it is
# the one they live in.
TOOLS="$(cd "$(dirname "$0")" && pwd)"
set -a; . "$TOOLS/release.conf"; set +a
cd "${PROJECT_DIR:-$TOOLS/..}"
# A fresh checkout has no import cache, and a headless export of one fails
# on class names it has not met yet.
[ -d .godot ] || "${GODOT:-/usr/local/bin/godot}" --headless --path . --import >/dev/null 2>&1 || true

UPLOAD=0
for arg in "$@"; do
	case "$arg" in
		--upload) UPLOAD=1 ;;
		*) echo "usage: $0 [--upload]" >&2; exit 2 ;;
	esac
done

GODOT="${GODOT:-/usr/local/bin/godot}"
NAME="$APP_NAME"
PROJ="build/ios/$NAME.xcodeproj"
EXPORT_OPTIONS="build/ios/$NAME/export_options.plist"
[ -f "$ASC_KEY_PATH" ] || { echo "No API key at $ASC_KEY_PATH (see $TOOLS/release.conf)." >&2; exit 2; }

SHORT_VERSION="$(awk -F'"' '/^application\/short_version=/{print $2; exit}' export_presets.cfg)"
BUILD="${BUILD:-$(ruby "$TOOLS/asc.rb" next-build)}"
echo "Version $SHORT_VERSION ($BUILD)"

# --- 0. Keep build/ out of the project ------------------------------------
# build/ sits inside the project, so Godot would scan and import the icons the
# last export generated and pack stale copies into the next PCK.
mkdir -p build
[ -f build/.gdignore ] || : > build/.gdignore

# --- 1. Export the Xcode project -------------------------------------------
# Godot rewrites the whole project directory, export_options.plist included.
echo "→ 1/3  Exporting the Godot iOS project…"
mkdir -p build/ios
"$GODOT" --headless --audio-driver Dummy --path . --export-release "${IOS_PRESET:-iOS}" "$PROJ"
PBXPROJ="$PROJ/project.pbxproj"
[ -f "$PBXPROJ" ] || { echo "No pbxproj written at $PBXPROJ" >&2; exit 3; }

# --- 1c. Automatic signing ---------------------------------------------------
# Godot exports Manual signing with no profile, which cannot archive headless.
# Under Automatic the archive is development-signed and -exportArchive re-signs
# it for distribution, so the identity moves to Apple Development too (Godot
# 4.6 wrote "iPhone Distribution", 4.8 writes "Apple Distribution").
/usr/bin/sed -i '' 's/CODE_SIGN_STYLE = "Manual"/CODE_SIGN_STYLE = "Automatic"/g' "$PBXPROJ"
/usr/bin/sed -i '' 's/CODE_SIGN_IDENTITY = "iPhone Distribution"/CODE_SIGN_IDENTITY = "Apple Development"/g; s/CODE_SIGN_IDENTITY = "Apple Distribution"/CODE_SIGN_IDENTITY = "Apple Development"/g; s/CODE_SIGN_IDENTITY = "iPhone Developer"/CODE_SIGN_IDENTITY = "Apple Development"/g' "$PBXPROJ"

# --- 1d. Info.plist ------------------------------------------------------------
INFO_PLIST="build/ios/$NAME/$NAME-Info.plist"
# Empty camera/microphone/photo purpose strings: the game uses none of those
# APIs, and an empty one reads to a reviewer as unfinished.
for key in NSCameraUsageDescription NSMicrophoneUsageDescription NSPhotoLibraryUsageDescription; do
	value="$(/usr/libexec/PlistBuddy -c "Print :$key" "$INFO_PLIST" 2>/dev/null || true)"
	[ -n "$value" ] || /usr/libexec/PlistBuddy -c "Delete :$key" "$INFO_PLIST" >/dev/null 2>&1 || true
done
# Top-level CFBundleIconName: without it App Store Connect rejects the build
# as ITMS-90713 even though the icon shows fine on a device.
/usr/libexec/PlistBuddy -c "Delete :CFBundleIconName" "$INFO_PLIST" >/dev/null 2>&1 || true
/usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$INFO_PLIST"
# The build number, set here so the preset (and git) never churn.
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$INFO_PLIST"

AUTH=(-allowProvisioningUpdates
	-authenticationKeyPath "$ASC_KEY_PATH"
	-authenticationKeyID "$ASC_KEY_ID"
	-authenticationKeyIssuerID "$ASC_ISSUER")

# --- 3. Archive -----------------------------------------------------------------
ARCHIVE="build/ios/$NAME.xcarchive"
rm -rf "$ARCHIVE"
echo "→ 2/3  Archiving (several minutes)…"
xcodebuild -project "$PROJ" -scheme "$NAME" -configuration Release \
	-destination "generic/platform=iOS" -archivePath "$ARCHIVE" \
	"${AUTH[@]}" archive -quiet
[ -d "$ARCHIVE" ] || { echo "No archive produced." >&2; exit 3; }

# --- 4. Export the .ipa ---------------------------------------------------------
EXPORT_DIR="build/ios/export"
rm -rf "$EXPORT_DIR"
echo "→ 3/3  Exporting the .ipa…"
# Godot's export_options.plist leaves automatic signing to pick a certificate,
# and it picks Apple's cloud-managed one, which an App Manager API key may not
# use ("Cloud signing permission error"). So the export signs manually: the
# Apple Distribution certificate in this Mac's keychain and an App Store
# profile the API key creates (or reuses) and installs.
PROFILE="$(ruby "$TOOLS/asc.rb" app-store-profile)"
cat > "$EXPORT_OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>teamID</key><string>$TEAM_ID</string>
	<key>signingStyle</key><string>manual</string>
	<key>signingCertificate</key><string>Apple Distribution</string>
	<key>provisioningProfiles</key>
	<dict><key>$BUNDLE_ID</key><string>$PROFILE</string></dict>
	<key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT_DIR" \
	-exportOptionsPlist "$EXPORT_OPTIONS" -quiet
IPA="$EXPORT_DIR/$NAME.ipa"
[ -f "$IPA" ] || { echo "No .ipa produced." >&2; exit 3; }
echo "✓ $IPA ($(du -h "$IPA" | cut -f1)), version $SHORT_VERSION ($BUILD)"

[ "$UPLOAD" = 1 ] || exit 0

# --- 5. Validate and upload -----------------------------------------------
# altool takes no key path: it looks for AuthKey_<id>.p8 in a few fixed places
# or in API_PRIVATE_KEYS_DIR. Validating first turns slow failures (duplicate
# build number, entitlements, icons) into a fast one.
export API_PRIVATE_KEYS_DIR="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)"
echo "→ Validating…"
xcrun altool --validate-app -f "$IPA" -t ios --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER"
echo "→ Uploading to App Store Connect…"
xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER"
echo "✓ Uploaded $SHORT_VERSION ($BUILD). It appears in TestFlight once Apple finishes processing."
