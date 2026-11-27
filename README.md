# VORTEX — Native iOS Offline Video Manager

VORTEX is a native Swift & SwiftUI iOS application (iOS 16.0+, iPhone 11 and newer) for analyzing authorized video sources, managing background downloads, and playing offline media with `AVKit`.

## Architecture

```
VORTEX/
├── App/          # App entry point, DI container, root tab shell
├── Core/         # Design tokens, navigation tabs, typed errors
├── Features/     # Modular MVVM screens (Home, Downloads, Library, Player, Settings)
├── Models/       # Domain models & iOS 17+ SwiftData preparation
├── Services/     # Protocol-driven Analyzer, URLSession Download, FileManager Library, Storage, Settings
├── Components/   # Reusable SwiftUI UI primitives & custom bottom navigation bar
├── Extensions/   # Hex color & byte/duration formatters
└── Resources/    # Info.plist & Assets.xcassets
```

## Opening in Xcode (macOS)

This repository was initialized on Windows and includes a [project.yml](project.yml) specification for **XcodeGen**:

1. Install XcodeGen on macOS (`brew install xcodegen`).
2. Run `xcodegen generate` in the repository root to generate `VORTEX.xcodeproj`.
3. Open `VORTEX.xcodeproj` in Xcode, add a 1024×1024 PNG to `VORTEX/Resources/Assets.xcassets/AppIcon.appiconset/`, select an iOS 16+ iPhone Simulator or device, build (`Cmd+B`), and run unit tests (`Cmd+U`).
