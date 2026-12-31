#!/bin/bash
# Run after a Developer ID install build, before submitting to Apple.
set -euo pipefail
app=${1:?Supply the path to Switcheroo.app}
identity=${2:?Supply the Developer ID Application identity}
framework="$app/Contents/Frameworks/Sparkle.framework"
version="$framework/Versions/Current"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" = com.andadinosaur.Switcheroo
# Xcode signs the framework but can leave Sparkle's embedded tools ad hoc.
# Preserve each helper's own entitlements.
for item in "$version/Autoupdate" "$version/Updater.app" "$version/XPCServices/"*.xpc "$framework" "$app"; do
    codesign --force --sign "$identity" --options runtime --timestamp \
        --preserve-metadata=identifier,entitlements "$item"
done
codesign --verify --strict --deep "$app"
