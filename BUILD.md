# Building MusicPractice

## Quick Start

Build and create a standalone `.app` bundle in one step:

```bash
./Scripts/bundle-app.sh
```

This creates `MusicPractice.app` in the repository root. You can:
- Double-click it in Finder
- Run `open MusicPractice.app` from the terminal
- Move it to `/Applications`

## Build Options

### Release build (default, optimized)

```bash
./Scripts/bundle-app.sh --release
```

### Debug build (faster compilation, includes debug symbols)

```bash
./Scripts/bundle-app.sh --debug
```

## Manual Build Steps

If you prefer to build manually without the bundling script:

### 1. Build the binary

```bash
swift build -c release
```

The binary is placed at `.build/release/MusicPractice`.

### 2. Run directly (without .app bundle)

```bash
swift run            # debug build
swift run -c release # release build
```

> **Note:** Running via `swift run` works but the app won't have a proper icon in the Dock and may behave differently in some macOS contexts (e.g., no app menu name).

### 3. Create .app bundle manually

```bash
# Create bundle structure
mkdir -p MusicPractice.app/Contents/{MacOS,Resources}

# Copy binary
cp .build/release/MusicPractice MusicPractice.app/Contents/MacOS/

# Copy icon
cp MusicPractice/Resources/AppIcon.icns MusicPractice.app/Contents/Resources/

# Create Info.plist (see Scripts/bundle-app.sh for a complete example)

# Sign for local use
codesign --force --deep --sign - MusicPractice.app
```

## Regenerating the App Icon

The app icon is generated programmatically:

```bash
swift Scripts/generate-icon.swift
```

This creates `MusicPractice/Resources/AppIcon.icns` from code (no external image editors needed).

## Requirements

- macOS 14.0+
- Swift 5.10+ (included with Xcode 15.3+)

## Distribution Notes

- The bundling script applies an **ad-hoc signature** suitable for local use
- For distribution to other users, you'll need a proper Apple Developer certificate
- The app is not notarized — recipients may need to right-click → Open on first launch
