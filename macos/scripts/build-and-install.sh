#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MACOS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_DIR="$(cd "$MACOS_DIR/.." && pwd)"

INSTALL_DIR="$HOME/Library/Input Methods"
APP_NAME="Arabizi.app"
APP_BUNDLE="$INSTALL_DIR/$APP_NAME"
BUNDLE_ID="com.arabizi.inputmethod.Arabizi"
MODE_ID="com.arabizi.inputmethod.Arabizi.mode"

echo "==> Building release binaries..."
swift build --package-path "$MACOS_DIR" -c release

BIN_DIR="$(swift build --package-path "$MACOS_DIR" -c release --show-bin-path)"
IME_BIN="$BIN_DIR/Arabizi"
CTL_BIN="$BIN_DIR/arabizi-ctl"

echo "==> Generating menu bar icon..."
ICON_TMP="$MACOS_DIR/.build/Arabizi.tiff"
swift "$SCRIPT_DIR/make-icon.swift" "$ICON_TMP"

echo "==> Staging $APP_NAME..."
STAGE_ROOT="$MACOS_DIR/.build/staging"
STAGED_BUNDLE="$STAGE_ROOT/$APP_NAME"
rm -rf "$STAGE_ROOT"
mkdir -p "$STAGED_BUNDLE/Contents/MacOS" "$STAGED_BUNDLE/Contents/Resources/en.lproj"

cp "$IME_BIN" "$STAGED_BUNDLE/Contents/MacOS/Arabizi"
cp "$MACOS_DIR/Resources/Info.plist" "$STAGED_BUNDLE/Contents/Info.plist"
cp "$MACOS_DIR/Resources/en.lproj/InfoPlist.strings" "$STAGED_BUNDLE/Contents/Resources/en.lproj/InfoPlist.strings"
cp "$REPO_DIR/words.txt" "$STAGED_BUNDLE/Contents/Resources/words.txt"
cp "$ICON_TMP" "$STAGED_BUNDLE/Contents/Resources/Arabizi.tiff"

SIGN_ID="${ARABIZI_CODESIGN_IDENTITY:-}"
if [[ -z "$SIGN_ID" ]]; then
    if security find-identity -v -p codesigning 2>/dev/null | grep -q "Developer ID Application:"; then
        SIGN_ID="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application:/ {print $2; exit}')"
    else
        SIGN_ID="-"
    fi
fi

echo "==> Code signing staged bundle ($SIGN_ID)..."
codesign --force --deep --sign "$SIGN_ID" "$STAGED_BUNDLE"
codesign --verify --verbose=2 "$STAGED_BUNDLE"

echo "==> Installing $APP_BUNDLE..."
mkdir -p "$INSTALL_DIR"
BACKUP_DIR=""
if [[ -e "$APP_BUNDLE" ]]; then
    BACKUP_DIR="$STAGE_ROOT/Arabizi.previous.app"
    mv "$APP_BUNDLE" "$BACKUP_DIR"
fi
mv "$STAGED_BUNDLE" "$APP_BUNDLE"
rm -rf "$STAGE_ROOT"

echo "==> Restarting any previous Arabizi IMK process..."
pkill -x Arabizi 2>/dev/null || true

echo "==> Registering input source..."
"$CTL_BIN" register "$APP_BUNDLE"
if ! "$CTL_BIN" is-enabled "$BUNDLE_ID" >/dev/null 2>&1; then
    "$CTL_BIN" enable "$BUNDLE_ID" || true
fi
if ! "$CTL_BIN" is-enabled "$MODE_ID" >/dev/null 2>&1; then
    "$CTL_BIN" enable "$MODE_ID" || true
fi

echo "==> Refreshing macOS input source switcher cache..."
"$CTL_BIN" refresh || true

echo "==> Current Arabizi TIS entries:"
"$CTL_BIN" list --all | grep -i arabizi || true
