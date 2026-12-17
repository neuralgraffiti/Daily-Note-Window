#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION="$(node -p "require('./package.json').version")"
SHORT_VERSION="${VERSION%%-*}"
BUILD_NUMBER="${APP_BUILD_NUMBER:-8}"
export CLANG_MODULE_CACHE_PATH="$ROOT/.build/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$ROOT/.build/ModuleCache"

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
APP="$ROOT/dist/Daily Note Window Standalone.app"
CONTENTS="$APP/Contents"
PLIST="$CONTENTS/Info.plist"

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN_DIR/DailyNoteWindowV2Launcher" "$CONTENTS/MacOS/DailyNoteWindowV2Launcher"
cp "$ROOT/.build/AppIconCompiled/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"
cp "$ROOT/.build/AppIconCompiled/Assets.car" "$CONTENTS/Resources/Assets.car"

plutil -create xml1 "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleDevelopmentRegion string zh_CN" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string DailyNoteWindowV2Launcher" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.nar.DailyNoteWindowStandalone" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleInfoDictionaryVersion string 6.0" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleName string 'Daily Note Window'" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string APPL" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $SHORT_VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $BUILD_NUMBER" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleGetInfoString string '$VERSION'" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :LSMinimumSystemVersion string 14.0" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :LSUIElement bool true" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :NSPrincipalClass string NSApplication" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :NSAccessibilityUsageDescription string 'Daily Note Window uses a double Option press to show or hide its dedicated editor window.'" "$PLIST"

codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
strings "$CONTENTS/MacOS/DailyNoteWindowV2Launcher" | grep -Fq "top-level entering run loop"
echo "$APP"
