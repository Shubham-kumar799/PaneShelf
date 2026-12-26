export const REPO_URL = 'https://github.com/Shubham-kumar799/PaneShelf'
export const RELEASES_URL = `${REPO_URL}/releases/latest`
export const ISSUES_URL = `${REPO_URL}/issues`

export interface AccentPreset {
  id: string
  name: string
  hex: string
}

export const ACCENT_PRESETS: AccentPreset[] = [
  { id: 'cobalt', name: 'Cobalt', hex: '#4F7DF3' },
  { id: 'indigo', name: 'Indigo', hex: '#6366F1' },
  { id: 'violet', name: 'Violet', hex: '#8B5CF6' },
  { id: 'fuchsia', name: 'Fuchsia', hex: '#D946EF' },
  { id: 'rose', name: 'Rose', hex: '#F43F5E' },
  { id: 'coral', name: 'Coral', hex: '#F97316' },
  { id: 'amber', name: 'Amber', hex: '#F59E0B' },
  { id: 'emerald', name: 'Emerald', hex: '#10B981' },
  { id: 'teal', name: 'Teal', hex: '#14B8A6' },
  { id: 'sky', name: 'Sky', hex: '#0EA5E9' },
  { id: 'slate', name: 'Slate', hex: '#64748B' },
  { id: 'graphite', name: 'Graphite', hex: '#71717A' },
]

export interface DemoShelf {
  id: string
  name: string
  color: string
  glyph: 'build' | 'design' | 'comms' | 'star' | 'terminal' | 'globe'
}

export interface DemoWindow {
  id: string
  shelfId: string | null
  appName: string
  appBadge: string
  appColor: string
  title: string
  alias?: string
  space: string
  fullScreen?: boolean
  previewHeadline: string
  previewLines: string[]
}

export const DEMO_SHELVES: DemoShelf[] = [
  { id: 'engineering', name: 'Engineering', color: '#4F7DF3', glyph: 'build' },
  { id: 'design', name: 'Design & Docs', color: '#8B5CF6', glyph: 'design' },
  { id: 'comms', name: 'Comms', color: '#10B981', glyph: 'comms' },
]

export const DEMO_WINDOWS: DemoWindow[] = [
  {
    id: 'w-xcode',
    shelfId: 'engineering',
    appName: 'Xcode',
    appBadge: 'Xc',
    appColor: '#1E88E5',
    title: 'PaneShelf — SidebarPanelController.swift',
    alias: 'iOS Simulator',
    space: 'Full Screen',
    fullScreen: true,
    previewHeadline: 'SidebarPanelController.swift',
    previewLines: [
      'final class SidebarPanelController {',
      '    func configureEdgePanel(edge: SidebarEdge) {',
      '        panel.level = .popUpMenu - 1',
      '        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]',
      '    }',
      '}',
    ],
  },
  {
    id: 'w-vscode',
    shelfId: 'engineering',
    appName: 'VS Code',
    appBadge: 'VS',
    appColor: '#007ACC',
    title: 'InteractiveDemo.tsx — PaneShelf',
    space: 'Desktop 2',
    previewHeadline: 'PaneShelf / website',
    previewLines: [
      'import { useState, useMemo } from "react"',
      'export function InteractiveDemo() {',
      '  const [edge, setEdge] = useState<"left" | "right">("left")',
      '  const [groupMode, setGroupMode] = useState<"shelves" | "apps">("shelves")',
      '}',
    ],
  },
  {
    id: 'w-terminal',
    shelfId: 'engineering',
    appName: 'Terminal',
    appBadge: '>_',
    appColor: '#334155',
    title: 'zsh — ~/code/PaneShelf/macos',
    alias: 'API Server',
    space: 'Desktop 1',
    previewHeadline: 'zsh — 120×34',
    previewLines: [
      '$ swift test --package-path macos',
      'Test Suite "PaneShelfCoreTests.xctest" passed.',
      'Executed 22 tests, with 0 failures (0.010s)',
      '$ ./scripts/build_app.sh --universal --dmg',
      '==> Created macos/dist/PaneShelf.dmg',
    ],
  },
  {
    id: 'w-figma',
    shelfId: 'design',
    appName: 'Figma',
    appBadge: 'Fg',
    appColor: '#A259FF',
    title: 'PaneShelf Landing Page — v2 Explorations',
    space: 'Desktop 3',
    previewHeadline: 'Landing Page · Frame 1440×900',
    previewLines: [
      '• Hero — Glass sidebar preview + 12 accents',
      '• Features — 6 native Swift capability cards',
      '• Shortcuts — Tactile macOS keycap grid',
      '• Install — Universal DMG + Build from source',
    ],
  },
  {
    id: 'w-safari',
    shelfId: 'design',
    appName: 'Safari',
    appBadge: 'Sf',
    appColor: '#0EA5E9',
    title: 'Apple Developer — ScreenCaptureKit Reference',
    space: 'Desktop 2',
    previewHeadline: 'developer.apple.com/documentation/screencapturekit',
    previewLines: [
      'SCScreenshotManager.captureImage(contentFilter:configuration:)',
      'Opt-in live window thumbnails gated by',
      'CGPreflightScreenCaptureAccess().',
      'No Screen Recording prompt on first launch.',
    ],
  },
  {
    id: 'w-slack',
    shelfId: 'comms',
    appName: 'Slack',
    appBadge: 'Sl',
    appColor: '#10B981',
    title: '#macos-releases — PaneShelf',
    space: 'Desktop 1',
    previewHeadline: '#macos-releases',
    previewLines: [
      'shubham: Moved app to macos/ and scaffolded website/.',
      'ci-bot: macOS 15 build passed — PaneShelf.dmg uploaded.',
      'review: Zero Electron, instant Space switching feels crisp.',
    ],
  },
  {
    id: 'w-linear',
    shelfId: null,
    appName: 'Linear',
    appBadge: 'Ln',
    appColor: '#6366F1',
    title: 'PS-42 · Cloudflare Pages preview deploy',
    space: 'Desktop 3',
    previewHeadline: 'PS-42 · In Progress',
    previewLines: [
      'Root directory: website',
      'Build command:  npm run build',
      'Output dir:     dist',
      'Status:         Ready for Cloudflare Pages',
    ],
  },
]

export interface FeatureItem {
  id: string
  title: string
  description: string
  icon: 'spaces' | 'shelves' | 'sidebar' | 'rename' | 'thumbnails' | 'swift'
}

export const FEATURES: FeatureItem[] = [
  {
    id: 'spaces',
    title: 'All-Spaces Discovery',
    description:
      'See every window across all macOS Spaces and full-screen apps in one list — or toggle to the current Space only. Click or press Return to jump straight to the exact window.',
    icon: 'spaces',
  },
  {
    id: 'shelves',
    title: 'Custom Project Shelves',
    description:
      'Group windows across apps into color-coded shelves with SF Symbols icons. Drag to assign or reorder, collapse sections, and keep assignments across relaunches.',
    icon: 'shelves',
  },
  {
    id: 'sidebar',
    title: 'Non-Activating Edge Sidebar',
    description:
      'Docks full-height to the left or right edge above full-screen windows. Toggle edge-hover reveal on or off, set your own toggle shortcut, and configure auto-hide delay (2s default) or pin it open.',
    icon: 'sidebar',
  },
  {
    id: 'rename',
    title: 'Custom Window Renaming',
    description:
      'Tell identical IDE or Terminal windows apart in a glance. Give any window a searchable custom alias via hover or right-click, with one-click reset to the original title.',
    icon: 'rename',
  },
  {
    id: 'thumbnails',
    title: 'Optional Live Thumbnails',
    description:
      'Powered by ScreenCaptureKit and gated cleanly behind CGPreflightScreenCaptureAccess(). Off by default so you never see a Screen Recording prompt unless you opt in.',
    icon: 'thumbnails',
  },
  {
    id: 'swift',
    title: '100% Native Swift',
    description:
      'Pure Swift, SwiftUI, AppKit, Accessibility API, and a dynamic SkyLight Space bridge. No Electron, no Dock icon clutter, no telemetry, and full sleep/wake recovery.',
    icon: 'swift',
  },
]

export interface ShortcutItem {
  keys: string[]
  action: string
  detail: string
}

export const SHORTCUTS: ShortcutItem[] = [
  { keys: ['⌥', 'S'], action: 'Toggle sidebar', detail: 'Customizable shortcut to reveal or hide from any app or full-screen Space' },
  { keys: ['⌘', 'F'], action: 'Focus search', detail: 'Jump into search and select existing text' },
  { keys: ['↑', '↓'], action: 'Move selection', detail: 'Navigate windows and shelves with wrap-around' },
  { keys: ['Return'], action: 'Focus window', detail: 'Switch Space and bring the exact window forward' },
  { keys: ['Esc'], action: 'Clear / dismiss', detail: 'Clear search query or tuck away auto-hide sidebar' },
  { keys: ['⌘', ','], action: 'Open Settings', detail: 'Configure edge, density, accent, and auto-hide delay' },
  { keys: ['⌘', 'Q'], action: 'Quit PaneShelf', detail: 'Cleanly exit from the sidebar or menu bar' },
]
