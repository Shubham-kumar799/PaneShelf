# PaneShelf

**PaneShelf** is a lightweight, native macOS window manager inspired by WindowShelf. Built purely with Swift, SwiftUI, AppKit, the macOS Accessibility API, ScreenCaptureKit, and Carbon HotKeys — no Electron, no Dock icon clutter, no persistent screen overlays.

## Features

- **Persistent, Non-Activating Sidebar (`NSPanel`)**
  - Docks to the **left** or **right** screen edge across all Spaces and alongside fullscreen apps.
  - **Locked Visible** mode reserves its width so window tiling automatically avoids overlapping the sidebar.
  - **Auto-Hide** mode retreats off-screen and reveals smoothly when hovering the 4px edge trigger strip.
  - **Multi-monitor aware**: pin to the primary display or automatically follow your mouse cursor across displays.
- **Custom Project Shelves & App Grouping**
  - Switch instantly between **Shelves** (cross-app task/project groups) and **Apps** grouping.
  - Create, rename, color-code (12 curated accents), pick icons (12 SF Symbols), reorder via drag-and-drop, and delete shelves.
  - Drag any window row onto a shelf header to organize it; assignments persist across relaunches using normalized window signatures (automatically handling `"— Edited"`, `"•"`, and trailing `*` dirty markers).
- **Sidebar-Aware Tiling (12 Single + 5 Group Layouts)**
  - Single-window positions: **Left Half, Right Half, Top Half, Bottom Half, Top-Left, Top-Right, Bottom-Left, Bottom-Right, Left Two-Thirds, Right Third, Maximize, Center**.
  - Group layouts: **Vertical Stack (Left / Center / Right), Side-by-Side Columns, Auto Grid**.
  - Uses a 3-step `position → size → position` Accessibility resize strategy and temporarily disables `AXEnhancedUserInterface` for smooth resizing across Electron, Chromium, and native apps.
- **Three-Level Visibility Control**
  - **Per-window**: minimize, restore, or close directly from hover buttons or context menus.
  - **Per-group**: toggle visibility with the eye icon, collapse groups (optionally minimizing their windows), or use **Show Only** Focus Mode to minimize everything else.
  - **All-at-once**: **Show Desktop** (`⌃⌥D`) minimizes visible windows and remembers them for one-click restore.
- **Optional Live Thumbnails**
  - Uses `ScreenCaptureKit` (`SCScreenshotManager.captureImage`) gated cleanly by `CGPreflightScreenCaptureAccess()`. Off by default so no Screen Recording prompt appears unless you opt in.
- **Native Polish**
  - Light / Dark / System appearance, compact / comfortable density, 12 accent themes, live multi-token search, full keyboard navigation (`↑` / `↓` / `Return` / `Esc` / `⌘F`), and Launch at Login (`SMAppService`).

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌥S` | Toggle / focus sidebar |
| `⌃⌥D` | Show Desktop / restore windows |
| `⌃⌥←` | Tile active window to Left Half |
| `⌃⌥→` | Tile active window to Right Half |
| `⌃⌥↑` | Tile active window to Top Half |
| `⌃⌥↓` | Tile active window to Bottom Half |
| `⌃⌥↩` | Maximize active window |
| `⌃⌥C` | Center active window |
| `↑` / `↓` | Move selection inside sidebar |
| `Return` | Focus selected window |
| `Esc` | Clear search or hide auto-hide sidebar |
| `⌘F` | Focus sidebar search field |

*(Tiling hotkeys can be toggled off in Settings → Behavior & Tiling.)*

## Architecture

```
PaneShelf/
├── Package.swift                       # Swift 5.9, macOS 14+
├── Resources/Info.plist                # Bundle metadata, LSUIElement, permission descriptions
├── scripts/
│   ├── build_app.sh                    # Build, icon gen, bundle, ad-hoc sign, optional DMG/install
│   └── generate_icon.swift             # CoreGraphics/AppKit .icns generator
├── .github/workflows/build-macos.yml   # GitHub Actions CI on macos-15
├── Sources/
│   ├── PaneShelfCore/                  # Pure-Foundation core (geometry, tiling, store, filter, nav)
│   └── PaneShelf/                      # Native AppKit + SwiftUI menu bar app
│       ├── main.swift
│       ├── AppDelegate.swift
│       ├── Models/
│       ├── Services/
│       ├── ViewModels/
│       └── Views/
└── Tests/
    └── PaneShelfCoreTests/             # XCTest unit tests for core logic
```

## Build & Install on macOS

**Requirements:** macOS 14.0 (Sonoma) or newer and Xcode Command Line Tools (`xcode-select --install`).

```bash
# 1. Run unit tests
swift test

# 2. Build, bundle, sign, install to /Applications, and launch
./scripts/build_app.sh --install --run

# Optional: build a distributable DMG (dist/PaneShelf.dmg)
./scripts/build_app.sh --dmg

# Optional: debug build
./scripts/build_app.sh --debug --run
```

> **Note:** Pushing this repository to GitHub triggers `.github/workflows/build-macos.yml` on `macos-15`, which runs `swift test`, builds the app bundle and `PaneShelf.dmg`, and uploads both as workflow artifacts.

## Permissions Setup

1. **Accessibility (Required)** — On first launch, click **Grant Accessibility** in the sidebar banner (or open **System Settings → Privacy & Security → Accessibility**) and enable **PaneShelf**.
   > Because local builds are ad-hoc signed, if you rebuild and replace `/Applications/PaneShelf.app`, macOS may ask you to toggle Accessibility off and back on once for the new binary.
2. **Screen Recording (Optional)** — Only needed if you enable **Live preview thumbnails** in **Settings → Appearance**.

## License

MIT License — see [LICENSE](LICENSE).
