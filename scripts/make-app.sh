#!/bin/bash
# Wraps the eventkit binary in eventkit.app and signs it.
#
# TCC identifies a bare executable by its path but an app bundle by its bundle
# ID, so the bundle keeps Calendar / Reminders access when the path changes
# (Homebrew installs every version into a different Cellar directory).
#
# usage: scripts/make-app.sh <binary> <output-dir> [signing-identity]
#        The identity defaults to "-" (ad-hoc).
set -euo pipefail

if [ $# -lt 2 ]; then
  echo "usage: $0 <binary> <output-dir> [signing-identity]" >&2
  exit 2
fi

SOURCES="$(cd "$(dirname "$0")/../Sources/eventkit" && pwd)"
BINARY="$1"
APP="$2/eventkit.app"
IDENTITY="${3:--}"

if [ -e "$APP" ]; then
  echo "$APP already exists" >&2
  exit 1
fi

mkdir -p "$APP/Contents/MacOS"
cp "$BINARY" "$APP/Contents/MacOS/eventkit"

PLIST="$APP/Contents/Info.plist"
VERSION="$("$BINARY" --version)"
cp "$SOURCES/Info.plist" "$PLIST"
plutil -insert CFBundleExecutable -string eventkit "$PLIST"
plutil -insert CFBundlePackageType -string APPL "$PLIST"
plutil -insert CFBundleShortVersionString -string "$VERSION" "$PLIST"
plutil -insert CFBundleVersion -string "$VERSION" "$PLIST"
plutil -insert LSMinimumSystemVersion -string 13.0 "$PLIST"
plutil -insert LSUIElement -bool true "$PLIST"

SIGN_FLAGS=(--force --options runtime --entitlements "$SOURCES/eventkit.entitlements")
if [ "$IDENTITY" != "-" ]; then
  SIGN_FLAGS+=(--timestamp)
fi
codesign "${SIGN_FLAGS[@]}" --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
