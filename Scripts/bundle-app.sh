#!/bin/bash
set -euo pipefail

# Builds MusicPractice.app — a standalone macOS application bundle.
# Usage: ./Scripts/bundle-app.sh [--release|--debug]

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
APP_NAME="MusicPractice"
BUNDLE_ID="com.musicpractice.app"
CONFIG="${1:---release}"
CONFIG_FLAG="${CONFIG#--}"

echo "Building $APP_NAME ($CONFIG_FLAG)..."
cd "$REPO_ROOT"
swift build -c "$CONFIG_FLAG"

# Locate the built binary
BUILD_DIR="$REPO_ROOT/.build/$CONFIG_FLAG"
BINARY="$BUILD_DIR/$APP_NAME"

if [ ! -f "$BINARY" ]; then
    echo "Error: Binary not found at $BINARY"
    exit 1
fi

# Create .app bundle structure
APP_DIR="$REPO_ROOT/$APP_NAME.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

# Copy binary
cp "$BINARY" "$APP_DIR/Contents/MacOS/$APP_NAME"

# Copy icon if it exists
ICON_PATH="$REPO_ROOT/MusicPractice/Resources/AppIcon.icns"
if [ -f "$ICON_PATH" ]; then
    cp "$ICON_PATH" "$APP_DIR/Contents/Resources/AppIcon.icns"
    ICON_ENTRY="<key>CFBundleIconFile</key>
	<string>AppIcon</string>"
else
    ICON_ENTRY=""
    echo "Warning: AppIcon.icns not found, building without icon."
fi

# Copy SwiftPM resource bundles (if any)
RESOURCE_BUNDLE="$BUILD_DIR/${APP_NAME}_${APP_NAME}.bundle"
if [ -d "$RESOURCE_BUNDLE" ]; then
    cp -R "$RESOURCE_BUNDLE" "$APP_DIR/Contents/Resources/"
fi

# Get version from git tag or default
VERSION=$(git describe --tags --abbrev=0 2>/dev/null || echo "1.0.0")
BUILD_NUMBER=$(git rev-list --count HEAD 2>/dev/null || echo "1")

# Generate Info.plist
cat > "$APP_DIR/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>${APP_NAME}</string>
	<key>CFBundleIdentifier</key>
	<string>${BUNDLE_ID}</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundleDisplayName</key>
	<string>Music Practice</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${BUILD_NUMBER}</string>
	${ICON_ENTRY}
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSSupportsAutomaticTermination</key>
	<true/>
	<key>NSSupportsSuddenTermination</key>
	<true/>
</dict>
</plist>
PLIST

# Ad-hoc code sign for local use
codesign --force --deep --sign - "$APP_DIR" 2>/dev/null && \
    echo "Signed $APP_NAME.app (ad-hoc)" || \
    echo "Warning: codesign failed, app may not launch on some systems."

echo ""
echo "✅ Built: $APP_DIR"
echo "   You can now:"
echo "   • Double-click $APP_NAME.app in Finder"
echo "   • Run: open $APP_DIR"
echo "   • Move it to /Applications"
