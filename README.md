# PaneShelf

**PaneShelf** is a lightweight, native macOS All-Spaces window and workspace manager inspired by WindowShelf. Built purely with Swift, SwiftUI, AppKit, the macOS Accessibility API, ScreenCaptureKit, a dynamic SkyLight Space bridge, and `CGEventTap` + Carbon global hotkeys — no Electron, no Dock icon clutter, no persistent screen overlays.

## Features

- **Non-Activating Full-Height Sidebar (`NSPanel`)**
  - Docks full-height to the **left** or **right** screen edge above full-screen windows (`.popUpMenu - 1` window level, keeping menus and context menus above the panel) with automatic sleep/wake recovery and App Nap opt-out (without blocking system sleep).
  - **Auto-Hide (Default)** retreats off-screen and reveals smoothly from the 6px edge trigger strip or `⌥S`. Closes automatically after 2 seconds off-panel with no interaction (configurable from 0.5s to 10.0s in Settings → Behavior) or immediately when clicking outside, and stays tucked away when switching Spaces.
  - **Locked Visible (Pinned)** mode keeps the sidebar open while you work.
  - **Multi-monitor aware**: pin to the primary display or automatically follow your mouse cursor across displays.
  - Minimal top bar without window-count clutter.
- **All-Spaces Window Discovery & Accurate Focus**
  - Lists windows across all macOS Spaces by default (toggleable to the current Space only in Settings → Behavior or the menu bar).
  - Accurately distinguishes multiple windows of the same app (for example, multiple IDE windows) without Safari tab-group duplicates.
  - Clicking a window or pressing `Return` jumps directly to the exact window and full-screen Space.
- **Custom Project Shelves & App Grouping**
  - Switch instantly between **Shelves** (cross-app task/project groups) and **Apps** grouping.
  - Create, edit, color-code (12 curated accents), pick icons (12 SF Symbols), reorder shelves via drag-and-drop, collapse/expand sections, and delete shelves.
  - Drag a window onto a shelf header or anywhere inside its expanded body to assign it — or use the row-hover **Move to Shelf** menu (`tray.and.arrow.down`) or right-click context menu.
  - Close windows directly from the context menu; shelf assignments persist across relaunches using normalized window signatures (automatically handling `"— Edited"`, `"•"`, and trailing `*` dirty markers).
- **Custom Window Renaming**
  - Rename any window (great for multiple IDE or Terminal windows with identical titles) via the row-hover pencil button or right-click **Rename Window…**, with one-click reset to the original title.
  - Custom aliases are searchable and persist across relaunches for uniquely titled windows.
- **Optional Live Thumbnails**
  - Uses `ScreenCaptureKit` (`SCScreenshotManager.captureImage`) gated cleanly by `CGPreflightScreenCaptureAccess()`. Off by default so no Screen Recording prompt appears unless you opt in.
- **Native Polish & Keyboard Workflow**
  - **System / Light / Dark** appearance (driven synchronously via AppKit `NSAppearance` to prevent mixed light/dark states), **Compact / Comfortable** row density, 12 accent colors, live multi-token search (matching custom aliases, window titles, and app names), standard text-editing shortcuts (`⌘A`/`C`/`X`/`V`/`Z`/`⇧⌘Z`) inside Search and sheets, `.activeAlways` AppKit hover tracking so hover controls work even while the non-activating panel is inactive, and Launch at Login (`SMAppService`).

> **Scope & Removed Features:** Window **tiling / stacking**, window **minimizing**, **Focus Mode**, and **Show Desktop** were intentionally removed. PaneShelf focuses on organizing and jumping between macOS Spaces and full-screen windows rather than resizing or minimizing them.

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌥S` | Toggle / focus sidebar |
| `⌘F` | Focus sidebar search field (and select existing text) |
| `↑` / `↓` | Move selection inside sidebar |
| `Return` | Focus selected window |
| `Esc` | Clear search or hide auto-hide sidebar |
| `⌘A` / `⌘C` / `⌘X` / `⌘V` | Select All / Copy / Cut / Paste in Search and sheets |
| `⌘Z` / `⇧⌘Z` | Undo / Redo in Search and sheets |
| `⌘,` | Open Settings |
| `⌘Q` | Quit PaneShelf |

## Architecture

```
PaneShelf/
├── .github/workflows/build-macos.yml   # GitHub Actions CI on macos-15 (scoped to macos/**)
├── macos/                              # Native macOS app (Swift Package)
│   ├── Package.swift                   # Swift 5.9, macOS 14+
│   ├── Resources/Info.plist            # Bundle metadata, LSUIElement, permission descriptions
│   ├── scripts/
│   │   ├── build_app.sh                # Build (native or universal), icon gen, bundle, Xcode/ad-hoc sign, DMG/install
│   │   └── generate_icon.swift         # CoreGraphics/AppKit .icns generator
│   ├── Sources/
│   │   ├── PaneShelfCore/              # Pure-Foundation core (geometry, shelf store, aliases, filter, keyboard nav)
│   │   └── PaneShelf/                  # Native AppKit + SwiftUI menu bar app
│   │       ├── main.swift
│   │       ├── AppDelegate.swift
│   │       ├── Models/
│   │       ├── Services/
│   │       │   ├── SkyLightBridge.swift    # Dynamic Space discovery & switching bridge
│   │       │   ├── HotKeyManager.swift     # Active CGEventTap + Carbon hotkey + global monitor fallback
│   │       │   ├── WindowMonitor.swift
│   │       │   ├── WindowActions.swift
│   │       │   ├── ThumbnailService.swift
│   │       │   └── ...
│   │       ├── ViewModels/
│   │       └── Views/
│   │           ├── HoverTrackingView.swift # AppKit .activeAlways hover bridge for non-activating panels
│   │           ├── SidebarPanelController.swift
│   │           ├── SidebarRootView.swift
│   │           ├── SettingsWindowController.swift
│   │           ├── SettingsView.swift
│   │           └── ...
│   └── Tests/
│       └── PaneShelfCoreTests/         # XCTest unit tests for core logic
└── website/                            # Vite + React + TypeScript static site (Cloudflare Pages)
```

## Build & Install on macOS

**Requirements:** macOS 14.0 (Sonoma) or newer and Xcode / Xcode Command Line Tools (`xcode-select --install`).

```bash
cd macos

# 1. Run unit tests
swift test

# 2. Build, bundle, sign, install to /Applications, and launch
./scripts/build_app.sh --install --run

# Optional: build a universal binary (arm64 + x86_64) and DMG (macos/dist/PaneShelf.dmg)
./scripts/build_app.sh --universal --dmg

# Optional: debug build
./scripts/build_app.sh --debug --run

# Optional: explicit codesign identity or forced ad-hoc signing
./scripts/build_app.sh --sign "Apple Development: Your Name (TEAMID)"
./scripts/build_app.sh --adhoc
```

**Signing behavior:** On local builds (when `CI` is unset), `macos/scripts/build_app.sh` automatically detects your **Developer ID Application** or **Apple Development** certificate from Xcode's keychain so rebuilds preserve Accessibility permissions and avoid Gatekeeper warnings. When no certificate is available (or in CI), it falls back to ad-hoc signing (`-`).

> **Note:** Pushing changes under `macos/` to GitHub triggers `.github/workflows/build-macos.yml` on `macos-15`, which runs `swift test`, builds the universal app bundle and `PaneShelf.dmg`, and uploads both as workflow artifacts.

## Website

The marketing site lives in `website/` and is built with Vite + React + TypeScript for static hosting on Cloudflare Pages.

```bash
cd website
npm install
npm run dev      # Start local dev server
npm run build    # Build static output into website/dist/
```

**Cloudflare Pages settings:**
- **Root directory:** `website`
- **Build command:** `npm run build`
- **Build output directory:** `dist`

## Permissions Setup

1. **Accessibility (Required)** — On first launch, click **Grant…** in the sidebar banner or **Settings → Permissions & About**, and enable **PaneShelf** in **System Settings → Privacy & Security → Accessibility** (on macOS 27, look under **Device Control / System & App Protection Override**).
   > Certificate-signed local builds keep Accessibility permission across rebuilds. Ad-hoc signed builds change code signature on every rebuild, so macOS may ask you to toggle permission off and back on once after replacing `/Applications/PaneShelf.app`.
2. **Screen Recording (Optional)** — Only needed if you enable **Show live window preview thumbnails** in **Settings → Appearance** (also provides instant window titles on unvisited Spaces).

## License

MIT License — see [LICENSE](LICENSE).
