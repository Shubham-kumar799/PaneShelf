import {
  useEffect,
  useMemo,
  useRef,
  useState,
  type CSSProperties,
  type DragEvent,
  type KeyboardEvent,
  type MouseEvent,
} from 'react'
import {
  ACCENT_PRESETS,
  DEMO_SHELVES,
  DEMO_WINDOWS,
  type DemoShelf,
  type DemoWindow,
} from '../data/paneshelfData'
import { AppIcon } from './AppIcon'
import {
  ChevronIcon,
  EllipsisIcon,
  GearIcon,
  OtherWindowsIcon,
  PencilIcon,
  PinIcon,
  PlusIcon,
  RefreshIcon,
  ShelfGlyph,
  SidebarEdgeIcon,
  TrayMoveIcon,
} from './DemoIcons'

interface InteractiveDemoProps {
  accentHex: string
  onAccentChange: (hex: string) => void
}

const SHELF_GLYPHS: DemoShelf['glyph'][] = ['build', 'design', 'comms', 'star', 'terminal', 'globe']

type ShelfModalState = { mode: 'create' } | { mode: 'edit'; shelf: DemoShelf } | null

interface ContextMenuState {
  windowId: string
  x: number
  y: number
}

interface MoveMenuState {
  windowId: string
  x: number
  y: number
}

interface ShelfMenuState {
  shelfId: string
  x: number
  y: number
}

export function InteractiveDemo({ accentHex, onAccentChange }: InteractiveDemoProps) {
  const [shelves, setShelves] = useState<DemoShelf[]>(DEMO_SHELVES)
  const [windows, setWindows] = useState<DemoWindow[]>(DEMO_WINDOWS)
  const [edge, setEdge] = useState<'left' | 'right'>('left')
  const [density, setDensity] = useState<'compact' | 'comfortable'>('comfortable')
  const [theme, setTheme] = useState<'dark' | 'light'>('dark')
  const [showThumbnails, setShowThumbnails] = useState(false)
  const [groupMode, setGroupMode] = useState<'shelves' | 'apps'>('shelves')
  const [isPinned, setIsPinned] = useState(true)
  const [isSidebarOpen, setIsSidebarOpen] = useState(true)
  const [query, setQuery] = useState('')
  const [activeId, setActiveId] = useState<string>(DEMO_WINDOWS[1].id)
  const [selectedId, setSelectedId] = useState<string | null>(null)
  const [collapsed, setCollapsed] = useState<Record<string, boolean>>({})
  const [statusMessage, setStatusMessage] = useState<string | null>(null)
  const [moveMenu, setMoveMenu] = useState<MoveMenuState | null>(null)
  const [shelfMenu, setShelfMenu] = useState<ShelfMenuState | null>(null)
  const [contextMenu, setContextMenu] = useState<ContextMenuState | null>(null)
  const [renamingWindowId, setRenamingWindowId] = useState<string | null>(null)
  const [renameDraft, setRenameDraft] = useState('')
  const [shelfModal, setShelfModal] = useState<ShelfModalState>(null)
  const [shelfNameDraft, setShelfNameDraft] = useState('')
  const [shelfColorDraft, setShelfColorDraft] = useState(ACCENT_PRESETS[0].hex)
  const [shelfGlyphDraft, setShelfGlyphDraft] = useState<DemoShelf['glyph']>('build')
  const [dragWindowId, setDragWindowId] = useState<string | null>(null)
  const [dropTargetSectionId, setDropTargetSectionId] = useState<string | null>(null)

  const frameRef = useRef<HTMLDivElement>(null)
  const statusTimerRef = useRef<number | null>(null)
  const autoHideTimerRef = useRef<number | null>(null)
  const searchInputRef = useRef<HTMLInputElement>(null)

  const isOverlayOpen = Boolean(
    moveMenu || shelfMenu || contextMenu || renamingWindowId || shelfModal
  )

  const showStatus = (msg: string) => {
    setStatusMessage(msg)
    if (statusTimerRef.current) window.clearTimeout(statusTimerRef.current)
    statusTimerRef.current = window.setTimeout(() => {
      setStatusMessage(null)
    }, 2200)
  }

  const cancelAutoHide = () => {
    if (autoHideTimerRef.current) {
      window.clearTimeout(autoHideTimerRef.current)
      autoHideTimerRef.current = null
    }
  }

  const scheduleAutoHide = () => {
    cancelAutoHide()
    if (isPinned || isOverlayOpen || dragWindowId) return
    autoHideTimerRef.current = window.setTimeout(() => {
      setIsSidebarOpen(false)
    }, 1100)
  }

  useEffect(() => {
    return () => {
      if (statusTimerRef.current) window.clearTimeout(statusTimerRef.current)
      if (autoHideTimerRef.current) window.clearTimeout(autoHideTimerRef.current)
    }
  }, [])

  useEffect(() => {
    const onDocClick = () => {
      setMoveMenu(null)
      setShelfMenu(null)
      setContextMenu(null)
    }
    window.addEventListener('click', onDocClick)
    return () => window.removeEventListener('click', onDocClick)
  }, [])

  const activeWindow = useMemo(
    () => windows.find((w) => w.id === activeId) ?? windows[0] ?? DEMO_WINDOWS[0],
    [windows, activeId]
  )

  const filteredWindows = useMemo(() => {
    const trimmed = query.trim().toLowerCase()
    if (!trimmed) return windows
    const tokens = trimmed.split(/\s+/)
    return windows.filter((w) => {
      const shelfName = shelves.find((s) => s.id === w.shelfId)?.name ?? ''
      const haystack = `${w.alias ?? ''} ${w.title} ${w.appName} ${w.space} ${shelfName}`.toLowerCase()
      return tokens.every((t) => haystack.includes(t))
    })
  }, [query, windows, shelves])

  const groupedByApp = useMemo(() => {
    const map = new Map<string, DemoWindow[]>()
    for (const win of filteredWindows) {
      const existing = map.get(win.appName) ?? []
      existing.push(win)
      map.set(win.appName, existing)
    }
    return Array.from(map.entries()).sort((a, b) => a[0].localeCompare(b[0]))
  }, [filteredWindows])

  const visibleRowIds = useMemo(() => {
    const ids: string[] = []
    if (groupMode === 'shelves') {
      for (const shelf of shelves) {
        if (!collapsed[shelf.id] || query.trim()) {
          for (const w of filteredWindows) {
            if (w.shelfId === shelf.id) ids.push(w.id)
          }
        }
      }
      for (const w of filteredWindows) {
        if (w.shelfId === null) ids.push(w.id)
      }
    } else {
      for (const [appName, items] of groupedByApp) {
        if (!collapsed[`app:${appName}`] || query.trim()) {
          for (const w of items) ids.push(w.id)
        }
      }
    }
    return ids
  }, [groupMode, shelves, collapsed, query, filteredWindows, groupedByApp])

  const toggleGroup = (key: string) => {
    setCollapsed((prev) => ({ ...prev, [key]: !prev[key] }))
  }

  const computeMenuPosition = (anchor: HTMLElement, menuWidth: number, menuHeight: number) => {
    const frameRect = frameRef.current?.getBoundingClientRect()
    const btnRect = anchor.getBoundingClientRect()
    if (!frameRect) return { x: 40, y: 80 }
    const preferredX = btnRect.right - frameRect.left - menuWidth
    const x = Math.min(Math.max(preferredX, 8), frameRect.width - menuWidth - 8)
    const spaceBelow = frameRect.bottom - btnRect.bottom
    const y =
      spaceBelow >= menuHeight + 8
        ? btnRect.bottom - frameRect.top + 4
        : Math.max(36, btnRect.top - frameRect.top - menuHeight - 4)
    return { x, y }
  }

  const focusWindow = (win: DemoWindow) => {
    setActiveId(win.id)
    setSelectedId(win.id)
    setMoveMenu(null)
    setShelfMenu(null)
    setContextMenu(null)
  }

  const moveWindowToShelf = (windowId: string, shelfId: string | null) => {
    setWindows((prev) => prev.map((w) => (w.id === windowId ? { ...w, shelfId } : w)))
    setMoveMenu(null)
    setContextMenu(null)
    if (shelfId) {
      const shelf = shelves.find((s) => s.id === shelfId)
      showStatus(`Moved to "${shelf?.name ?? 'Shelf'}"`)
    } else {
      showStatus('Removed from shelf')
    }
  }

  const closeWindow = (windowId: string) => {
    const target = windows.find((w) => w.id === windowId)
    setWindows((prev) => prev.filter((w) => w.id !== windowId))
    setContextMenu(null)
    if (target) {
      showStatus(`Closed "${target.alias ?? target.title}"`)
    }
    if (activeId === windowId) {
      const next = windows.find((w) => w.id !== windowId)
      if (next) setActiveId(next.id)
    }
  }

  const openRename = (win: DemoWindow) => {
    setRenameDraft(win.alias ?? win.title)
    setRenamingWindowId(win.id)
    setMoveMenu(null)
    setShelfMenu(null)
    setContextMenu(null)
  }

  const saveRename = (newName: string) => {
    if (!renamingWindowId) return
    const trimmed = newName.trim()
    setWindows((prev) =>
      prev.map((w) => (w.id === renamingWindowId ? { ...w, alias: trimmed || undefined } : w))
    )
    setRenamingWindowId(null)
    showStatus(trimmed ? `Renamed to "${trimmed}"` : 'Reset window name')
  }

  const openCreateShelf = () => {
    setShelfNameDraft('')
    setShelfColorDraft(accentHex)
    setShelfGlyphDraft('star')
    setShelfModal({ mode: 'create' })
    setMoveMenu(null)
    setShelfMenu(null)
  }

  const openEditShelf = (shelf: DemoShelf) => {
    setShelfNameDraft(shelf.name)
    setShelfColorDraft(shelf.color)
    setShelfGlyphDraft(shelf.glyph)
    setShelfModal({ mode: 'edit', shelf })
    setShelfMenu(null)
  }

  const saveShelf = () => {
    if (!shelfModal) return
    const name = shelfNameDraft.trim() || 'Untitled Shelf'
    if (shelfModal.mode === 'create') {
      const id = `shelf-${Date.now()}`
      setShelves((prev) => [
        ...prev,
        { id, name, color: shelfColorDraft, glyph: shelfGlyphDraft },
      ])
      setGroupMode('shelves')
      showStatus(`Created shelf "${name}"`)
    } else {
      const editId = shelfModal.shelf.id
      setShelves((prev) =>
        prev.map((s) =>
          s.id === editId ? { ...s, name, color: shelfColorDraft, glyph: shelfGlyphDraft } : s
        )
      )
      showStatus(`Updated shelf "${name}"`)
    }
    setShelfModal(null)
  }

  const deleteShelf = (shelf: DemoShelf) => {
    setShelves((prev) => prev.filter((s) => s.id !== shelf.id))
    setWindows((prev) => prev.map((w) => (w.shelfId === shelf.id ? { ...w, shelfId: null } : w)))
    setShelfMenu(null)
    showStatus(`Deleted shelf "${shelf.name}"`)
  }

  const handleRowContextMenu = (e: MouseEvent, win: DemoWindow) => {
    e.preventDefault()
    e.stopPropagation()
    const rect = frameRef.current?.getBoundingClientRect()
    const x = rect ? Math.min(Math.max(e.clientX - rect.left, 8), rect.width - 210) : 40
    const y = rect ? Math.min(Math.max(e.clientY - rect.top, 36), rect.height - 220) : 80
    setMoveMenu(null)
    setShelfMenu(null)
    setContextMenu({ windowId: win.id, x, y })
  }

  const handleSidebarKeyDown = (e: KeyboardEvent) => {
    if (e.key === 'f' && (e.metaKey || e.ctrlKey)) {
      e.preventDefault()
      searchInputRef.current?.focus()
      searchInputRef.current?.select()
      return
    }
    if (e.key === 'ArrowDown') {
      e.preventDefault()
      if (visibleRowIds.length === 0) return
      const idx = selectedId ? visibleRowIds.indexOf(selectedId) : -1
      setSelectedId(visibleRowIds[(idx + 1) % visibleRowIds.length])
      return
    }
    if (e.key === 'ArrowUp') {
      e.preventDefault()
      if (visibleRowIds.length === 0) return
      const idx = selectedId ? visibleRowIds.indexOf(selectedId) : 0
      setSelectedId(visibleRowIds[(idx - 1 + visibleRowIds.length) % visibleRowIds.length])
      return
    }
    if (e.key === 'Enter' && selectedId && !renamingWindowId && !shelfModal) {
      const target = windows.find((w) => w.id === selectedId)
      if (target) focusWindow(target)
      return
    }
    if (e.key === 'Escape') {
      if (moveMenu || shelfMenu || contextMenu) {
        setMoveMenu(null)
        setShelfMenu(null)
        setContextMenu(null)
      } else if (query) {
        setQuery('')
      } else if (!isPinned) {
        setIsSidebarOpen(false)
      }
    }
  }

  const handleDragStart = (e: DragEvent, win: DemoWindow) => {
    setDragWindowId(win.id)
    e.dataTransfer.setData('text/plain', `window:${win.id}`)
    e.dataTransfer.effectAllowed = 'move'
  }

  const handleDragEnd = () => {
    setDragWindowId(null)
    setDropTargetSectionId(null)
  }

  const handleSectionDragOver = (e: DragEvent, sectionKey: string) => {
    if (groupMode !== 'shelves') return
    e.preventDefault()
    e.dataTransfer.dropEffect = 'move'
    if (dropTargetSectionId !== sectionKey) {
      setDropTargetSectionId(sectionKey)
    }
  }

  const handleSectionDrop = (e: DragEvent, shelfId: string | null) => {
    e.preventDefault()
    const payload = e.dataTransfer.getData('text/plain')
    const winId = payload.startsWith('window:') ? payload.slice(7) : dragWindowId
    if (winId) {
      moveWindowToShelf(winId, shelfId)
    }
    setDragWindowId(null)
    setDropTargetSectionId(null)
  }

  const renderWindowRow = (win: DemoWindow, showAppBadge = true) => {
    const isFocused = win.id === activeWindow.id
    const isSelected = win.id === selectedId && win.id !== activeWindow.id
    const isOffSpace = win.space !== activeWindow.space
    const isMoveOpen = moveMenu?.windowId === win.id
    const title = win.alias ?? win.title
    const subtitle = win.alias ? `${win.appName} · ${win.title}` : showAppBadge ? win.appName : null

    return (
      <div
        key={win.id}
        className={`demo-row ${isFocused ? 'is-focused' : ''} ${isSelected ? 'is-selected' : ''} ${isMoveOpen ? 'is-menu-open' : ''}`}
        draggable
        onDragStart={(e) => handleDragStart(e, win)}
        onDragEnd={handleDragEnd}
        onClick={() => focusWindow(win)}
        onContextMenu={(e) => handleRowContextMenu(e, win)}
        role="button"
        tabIndex={0}
        onKeyDown={(e) => {
          if (e.key === 'Enter' || e.key === ' ') {
            e.preventDefault()
            focusWindow(win)
          }
        }}
      >
        <div className="demo-row-main">
          <span className={`demo-focus-dot ${isFocused ? 'is-on' : ''}`} aria-hidden="true" />
          {showAppBadge && (
            <span
              className="demo-app-badge"
              style={{ background: win.appColor }}
              aria-hidden="true"
            >
              {win.appBadge}
            </span>
          )}
          <span className="demo-row-text">
            <span className="demo-row-title">{title}</span>
            {subtitle && <span className="demo-row-sub">{subtitle}</span>}
          </span>

          {isOffSpace && (
            <span
              className={`demo-space-tag ${win.fullScreen ? 'is-fs' : ''}`}
              title={`Switch to ${win.space}`}
            >
              {win.space}
            </span>
          )}

          <div
            className="demo-row-actions"
            onClick={(e) => e.stopPropagation()}
          >
            <button
              type="button"
              className="demo-row-action-btn"
              title="Move to Shelf"
              aria-label="Move to Shelf"
              onClick={(e) => {
                setShelfMenu(null)
                setContextMenu(null)
                if (moveMenu?.windowId === win.id) {
                  setMoveMenu(null)
                } else {
                  const estHeight = (shelves.length + (win.shelfId !== null ? 2 : 1)) * 28 + 20
                  const pos = computeMenuPosition(e.currentTarget, 176, estHeight)
                  setMoveMenu({ windowId: win.id, ...pos })
                }
              }}
            >
              <TrayMoveIcon />
            </button>

            <button
              type="button"
              className="demo-row-action-btn"
              title="Rename Window"
              aria-label="Rename Window"
              onClick={() => openRename(win)}
            >
              <PencilIcon />
            </button>
          </div>
        </div>

        {showThumbnails && (
          <div className="demo-row-thumb">
            <div className="demo-thumb-bar">
              <span className="demo-thumb-dots"><i /><i /><i /></span>
              <span className="demo-thumb-label">{win.appName}</span>
            </div>
            <div className="demo-thumb-lines">
              {win.previewLines.slice(0, 3).map((line, i) => (
                <div key={i} className="demo-thumb-line">{line}</div>
              ))}
            </div>
          </div>
        )}
      </div>
    )
  }

  const unassignedWindows = filteredWindows.filter((w) => w.shelfId === null)
  const renamingWindow = renamingWindowId ? windows.find((w) => w.id === renamingWindowId) : null
  const contextWindow = contextMenu ? windows.find((w) => w.id === contextMenu.windowId) : null
  const moveMenuWindow = moveMenu ? windows.find((w) => w.id === moveMenu.windowId) : null
  const shelfMenuTarget = shelfMenu ? shelves.find((s) => s.id === shelfMenu.shelfId) : null

  return (
    <div
      className="demo-wrapper"
      style={{ '--app-accent': accentHex } as CSSProperties}
    >
      <div
        ref={frameRef}
        className={`demo-frame demo-frame--${theme}`}
        onKeyDown={handleSidebarKeyDown}
      >
        <div className="demo-menubar">
          <div className="demo-menubar-left">
            <AppIcon size={16} className="demo-menubar-logo" />
            <strong>{activeWindow.appName}</strong>
            <span className="demo-menu-item">File</span>
            <span className="demo-menu-item">Edit</span>
            <span className="demo-menu-item">View</span>
            <span className="demo-menu-item">Window</span>
          </div>
          <div className="demo-menubar-right">
            <span className="demo-space-pill">{activeWindow.space}</span>
            <span className="demo-clock">9:41 AM</span>
          </div>
        </div>

        <div
          className={`demo-desktop demo-desktop--${edge}`}
          onClick={() => {
            if (!isPinned && isSidebarOpen && !isOverlayOpen) {
              setIsSidebarOpen(false)
            }
          }}
        >
          {/* Edge Trigger Strip (when auto-hidden) */}
          {!isPinned && !isSidebarOpen && (
            <button
              type="button"
              className={`demo-edge-trigger demo-edge-trigger--${edge}`}
              aria-label="Reveal PaneShelf sidebar"
              title="Hover or click to reveal PaneShelf"
              onMouseEnter={() => {
                cancelAutoHide()
                setIsSidebarOpen(true)
              }}
              onClick={(e) => {
                e.stopPropagation()
                setIsSidebarOpen(true)
              }}
            >
              <span className="demo-edge-pill" />
            </button>
          )}

          {/* Sliding Sidebar Panel */}
          <aside
            className={`demo-sidebar demo-sidebar--${edge} demo-sidebar--${density} ${isSidebarOpen ? 'is-open' : 'is-hidden'}`}
            aria-label="Interactive PaneShelf sidebar preview"
            onClick={(e) => e.stopPropagation()}
            onMouseEnter={cancelAutoHide}
            onMouseLeave={scheduleAutoHide}
          >
            <div className="demo-sidebar-top">
              <div className="demo-sidebar-brandbar">
                <div className="demo-sidebar-brand">
                  <button
                    type="button"
                    className="demo-sidebar-edge-badge"
                    title="Hide Sidebar (⌥S)"
                    aria-label="Hide Sidebar"
                    onClick={() => {
                      setIsPinned(false)
                      setIsSidebarOpen(false)
                    }}
                  >
                    <SidebarEdgeIcon edge={edge} />
                  </button>
                  <span className="demo-sidebar-name">PaneShelf</span>
                </div>
                <div className="demo-sidebar-actions">
                  <button
                    type="button"
                    className="demo-icon-btn"
                    title="New Shelf"
                    aria-label="New Shelf"
                    onClick={openCreateShelf}
                  >
                    <PlusIcon />
                  </button>
                  <button
                    type="button"
                    className={`demo-icon-btn ${isPinned ? 'is-pinned' : ''}`}
                    title={isPinned ? 'Switch to Auto-Hide' : 'Lock Sidebar Visible'}
                    aria-label={isPinned ? 'Switch to Auto-Hide' : 'Lock Sidebar Visible'}
                    aria-pressed={isPinned}
                    onClick={() => {
                      const next = !isPinned
                      setIsPinned(next)
                      if (next) {
                        cancelAutoHide()
                        setIsSidebarOpen(true)
                        showStatus('Sidebar pinned')
                      } else {
                        showStatus('Auto-hide enabled')
                      }
                    }}
                  >
                    <PinIcon pinned={isPinned} />
                  </button>
                  <button
                    type="button"
                    className="demo-icon-btn"
                    title="Settings…"
                    aria-label="Settings"
                    onClick={() => showStatus('Use controls below to preview settings')}
                  >
                    <GearIcon />
                  </button>
                </div>
              </div>

              <div className="demo-segmented" role="tablist" aria-label="Grouping mode">
                <button
                  type="button"
                  role="tab"
                  aria-selected={groupMode === 'shelves'}
                  className={groupMode === 'shelves' ? 'is-active' : ''}
                  onClick={() => setGroupMode('shelves')}
                >
                  Shelves
                </button>
                <button
                  type="button"
                  role="tab"
                  aria-selected={groupMode === 'apps'}
                  className={groupMode === 'apps' ? 'is-active' : ''}
                  onClick={() => setGroupMode('apps')}
                >
                  Apps
                </button>
              </div>

              <label className="demo-search">
                <svg width="12" height="12" viewBox="0 0 16 16" fill="none" aria-hidden="true">
                  <circle cx="7" cy="7" r="4.8" stroke="currentColor" strokeWidth="1.5" />
                  <path d="M10.7 10.7 14 14" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" />
                </svg>
                <input
                  ref={searchInputRef}
                  type="search"
                  value={query}
                  onChange={(e) => setQuery(e.target.value)}
                  placeholder="Filter windows…"
                  aria-label="Filter demo windows"
                />
                {query ? (
                  <button
                    type="button"
                    className="demo-search-clear"
                    onClick={() => setQuery('')}
                    aria-label="Clear search"
                  >
                    ×
                  </button>
                ) : (
                  <kbd className="demo-search-kbd">⌘F</kbd>
                )}
              </label>
            </div>

            <div
              className="demo-sidebar-list"
              onScroll={() => {
                setMoveMenu(null)
                setShelfMenu(null)
                setContextMenu(null)
              }}
            >
              {filteredWindows.length === 0 && query.trim() ? (
                <div className="demo-empty">
                  <div>No matching windows</div>
                  <button
                    type="button"
                    className="demo-empty-btn"
                    onClick={() => setQuery('')}
                  >
                    Clear Filter
                  </button>
                </div>
              ) : groupMode === 'shelves' ? (
                <>
                  {shelves.map((shelf) => {
                    const items = filteredWindows.filter((w) => w.shelfId === shelf.id)
                    if (query.trim() && items.length === 0) return null
                    const isCollapsed = Boolean(collapsed[shelf.id]) && !query.trim()
                    const isTargeted = dropTargetSectionId === shelf.id
                    const isMenuOpen = shelfMenu?.shelfId === shelf.id

                    return (
                      <section
                        key={shelf.id}
                        className={`demo-section ${isTargeted ? 'is-drop-targeted' : ''}`}
                        style={
                          isTargeted
                            ? ({ '--drop-color': shelf.color } as CSSProperties)
                            : undefined
                        }
                        onDragOver={(e) => handleSectionDragOver(e, shelf.id)}
                        onDragLeave={() => setDropTargetSectionId((prev) => (prev === shelf.id ? null : prev))}
                        onDrop={(e) => handleSectionDrop(e, shelf.id)}
                      >
                        <div className={`demo-section-header ${isMenuOpen ? 'is-menu-open' : ''}`}>
                          <button
                            type="button"
                            className="demo-section-toggle"
                            onClick={() => toggleGroup(shelf.id)}
                            aria-expanded={!isCollapsed}
                          >
                            <span className={`demo-chevron ${isCollapsed ? 'is-collapsed' : ''}`}>
                              <ChevronIcon />
                            </span>
                            <span
                              className="demo-section-icon"
                              style={{ background: shelf.color, color: '#fff' }}
                            >
                              <ShelfGlyph glyph={shelf.glyph} />
                            </span>
                            <span className="demo-section-title">{shelf.name}</span>
                            <span className="demo-section-count">{items.length}</span>
                          </button>

                          <button
                            type="button"
                            className="demo-section-ellipsis"
                            title="Shelf Options"
                            aria-label={`${shelf.name} options`}
                            onClick={(e) => {
                              e.stopPropagation()
                              setMoveMenu(null)
                              setContextMenu(null)
                              if (shelfMenu?.shelfId === shelf.id) {
                                setShelfMenu(null)
                              } else {
                                const pos = computeMenuPosition(e.currentTarget, 160, 74)
                                setShelfMenu({ shelfId: shelf.id, ...pos })
                              }
                            }}
                          >
                            <EllipsisIcon />
                          </button>
                        </div>

                        {!isCollapsed && (
                          <div className="demo-section-rows">
                            {items.length === 0 ? (
                              <div className="demo-drop-hint">Drag windows here</div>
                            ) : (
                              items.map((win) => renderWindowRow(win, true))
                            )}
                          </div>
                        )}
                      </section>
                    )
                  })}

                  {(unassignedWindows.length > 0 || !query.trim()) && (
                    <section
                      className={`demo-section ${dropTargetSectionId === 'unassigned' ? 'is-drop-targeted' : ''}`}
                      style={
                        dropTargetSectionId === 'unassigned'
                          ? ({ '--drop-color': '#64748B' } as CSSProperties)
                          : undefined
                      }
                      onDragOver={(e) => handleSectionDragOver(e, 'unassigned')}
                      onDragLeave={() => setDropTargetSectionId((prev) => (prev === 'unassigned' ? null : prev))}
                      onDrop={(e) => handleSectionDrop(e, null)}
                    >
                      <div className="demo-section-header demo-section-header--static">
                        <span className="demo-unassigned-icon"><OtherWindowsIcon /></span>
                        <span className="demo-section-title">Other Windows</span>
                        <span className="demo-section-count">{unassignedWindows.length}</span>
                      </div>
                      <div className="demo-section-rows">
                        {unassignedWindows.length === 0 ? (
                          <div className="demo-drop-hint">All windows organized</div>
                        ) : (
                          unassignedWindows.map((win) => renderWindowRow(win, true))
                        )}
                      </div>
                    </section>
                  )}
                </>
              ) : (
                groupedByApp.map(([appName, items]) => {
                  const isCollapsed = Boolean(collapsed[`app:${appName}`]) && !query.trim()
                  const sample = items[0]
                  return (
                    <section key={appName} className="demo-section">
                      <div className="demo-section-header">
                        <button
                          type="button"
                          className="demo-section-toggle"
                          onClick={() => toggleGroup(`app:${appName}`)}
                          aria-expanded={!isCollapsed}
                        >
                          <span className={`demo-chevron ${isCollapsed ? 'is-collapsed' : ''}`}>▾</span>
                          <span
                            className="demo-app-badge demo-app-badge--sm"
                            style={{ background: sample.appColor }}
                            aria-hidden="true"
                          >
                            {sample.appBadge}
                          </span>
                          <span className="demo-section-title">{appName}</span>
                          <span className="demo-section-count">{items.length}</span>
                        </button>
                      </div>
                      {!isCollapsed && (
                        <div className="demo-section-rows">
                          {items.map((win) => renderWindowRow(win, false))}
                        </div>
                      )}
                    </section>
                  )
                })
              )}
            </div>

            <div className="demo-sidebar-footer">
              {statusMessage ? (
                <span className="demo-footer-status">{statusMessage}</span>
              ) : (
                <span>↑↓ Navigate · ↩ Focus · ⌥S Toggle</span>
              )}
              <button
                type="button"
                className="demo-refresh-btn"
                title="Refresh Windows"
                aria-label="Refresh Windows"
                onClick={() => {
                  if (windows.length === 0) setWindows(DEMO_WINDOWS)
                  showStatus('Refreshed windows')
                }}
              >
                <RefreshIcon />
              </button>
            </div>
          </aside>

          {/* Mock Desktop Active Window */}
          <div className="demo-stage">
            <div key={activeWindow.id} className="demo-window-card">
              <div className="demo-window-chrome">
                <span className="demo-lights" aria-hidden="true">
                  <i className="is-red" />
                  <i className="is-yellow" />
                  <i className="is-green" />
                </span>
                <span className="demo-window-title">
                  {activeWindow.alias ? `${activeWindow.alias} — ` : ''}
                  {activeWindow.title}
                </span>
                <span className="demo-window-badge">{activeWindow.space}</span>
              </div>
              <div className="demo-window-body">
                <div className="demo-window-app-row">
                  <span
                    className="demo-app-badge demo-app-badge--lg"
                    style={{ background: activeWindow.appColor }}
                    aria-hidden="true"
                  >
                    {activeWindow.appBadge}
                  </span>
                  <div>
                    <div className="demo-window-heading">{activeWindow.previewHeadline}</div>
                    <div className="demo-window-meta">
                      Focused via PaneShelf · {activeWindow.appName}
                      {activeWindow.alias ? ` · Alias: "${activeWindow.alias}"` : ''}
                    </div>
                  </div>
                </div>
                <pre className="demo-window-code">
                  {activeWindow.previewLines.map((line, i) => (
                    <div key={i} className="demo-code-line">
                      <span className="demo-line-num">{i + 1}</span>
                      <span>{line}</span>
                    </div>
                  ))}
                </pre>
              </div>
            </div>
          </div>
        </div>

        {/* Portal-level Move to Shelf menu (always above scrolling rows) */}
        {moveMenu && moveMenuWindow && (
          <div
            className="demo-popover-menu"
            style={{ left: moveMenu.x, top: moveMenu.y }}
            onClick={(e) => e.stopPropagation()}
          >
            {shelves.map((shelf) => (
              <button
                key={shelf.id}
                type="button"
                className="demo-popover-item"
                onClick={() => moveWindowToShelf(moveMenuWindow.id, shelf.id)}
              >
                <span className="demo-popover-dot" style={{ background: shelf.color }} />
                <span className="demo-popover-label">{shelf.name}</span>
                {moveMenuWindow.shelfId === shelf.id && <span className="demo-popover-check">✓</span>}
              </button>
            ))}
            {moveMenuWindow.shelfId !== null && (
              <>
                <div className="demo-popover-sep" />
                <button
                  type="button"
                  className="demo-popover-item"
                  onClick={() => moveWindowToShelf(moveMenuWindow.id, null)}
                >
                  Remove from Shelf
                </button>
              </>
            )}
            <div className="demo-popover-sep" />
            <button
              type="button"
              className="demo-popover-item"
              onClick={openCreateShelf}
            >
              + New Shelf…
            </button>
          </div>
        )}

        {/* Portal-level Shelf Options menu (always above scrolling rows) */}
        {shelfMenu && shelfMenuTarget && (
          <div
            className="demo-popover-menu"
            style={{ left: shelfMenu.x, top: shelfMenu.y }}
            onClick={(e) => e.stopPropagation()}
          >
            <button
              type="button"
              className="demo-popover-item"
              onClick={() => openEditShelf(shelfMenuTarget)}
            >
              Edit Shelf…
            </button>
            <button
              type="button"
              className="demo-popover-item is-danger"
              onClick={() => deleteShelf(shelfMenuTarget)}
            >
              Delete Shelf
            </button>
          </div>
        )}

        {/* Right-click context menu */}
        {contextMenu && contextWindow && (
          <div
            className="demo-context-menu"
            style={{ left: contextMenu.x, top: contextMenu.y }}
            onClick={(e) => e.stopPropagation()}
          >
            <button
              type="button"
              className="demo-popover-item"
              onClick={() => focusWindow(contextWindow)}
            >
              Focus Window
            </button>
            <button
              type="button"
              className="demo-popover-item"
              onClick={() => openRename(contextWindow)}
            >
              Rename Window…
            </button>
            {contextWindow.alias && (
              <button
                type="button"
                className="demo-popover-item"
                onClick={() => {
                  setWindows((prev) =>
                    prev.map((w) =>
                      w.id === contextWindow.id ? { ...w, alias: undefined } : w
                    )
                  )
                  setContextMenu(null)
                  showStatus('Reset window name')
                }}
              >
                Reset Custom Name
              </button>
            )}
            <div className="demo-popover-sep" />
            <div className="demo-context-heading">Move to Shelf</div>
            {shelves.map((shelf) => (
              <button
                key={shelf.id}
                type="button"
                className="demo-popover-item"
                onClick={() => moveWindowToShelf(contextWindow.id, shelf.id)}
              >
                <span className="demo-popover-dot" style={{ background: shelf.color }} />
                <span className="demo-popover-label">{shelf.name}</span>
                {contextWindow.shelfId === shelf.id && <span className="demo-popover-check">✓</span>}
              </button>
            ))}
            {contextWindow.shelfId !== null && (
              <button
                type="button"
                className="demo-popover-item"
                onClick={() => moveWindowToShelf(contextWindow.id, null)}
              >
                Remove from Shelf
              </button>
            )}
            <div className="demo-popover-sep" />
            <button
              type="button"
              className="demo-popover-item is-danger"
              onClick={() => closeWindow(contextWindow.id)}
            >
              Close Window
            </button>
          </div>
        )}

        {/* Rename Window Sheet */}
        {renamingWindow && (
          <div className="demo-sheet-backdrop" onClick={() => setRenamingWindowId(null)}>
            <div className="demo-sheet" onClick={(e) => e.stopPropagation()}>
              <h4>Rename Window</h4>
              <label className="demo-sheet-label">
                <span>Custom Name</span>
                <input
                  autoFocus
                  type="text"
                  value={renameDraft}
                  onChange={(e) => setRenameDraft(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') saveRename(renameDraft)
                    if (e.key === 'Escape') setRenamingWindowId(null)
                  }}
                  placeholder="e.g. API Server, Docs, Refactor"
                />
              </label>
              <div className="demo-sheet-meta">
                <span>Original Window</span>
                <p>{renamingWindow.appName} — {renamingWindow.title}</p>
              </div>
              <div className="demo-sheet-actions">
                {renamingWindow.alias && (
                  <button
                    type="button"
                    className="demo-sheet-btn demo-sheet-btn--ghost"
                    onClick={() => saveRename('')}
                  >
                    Reset
                  </button>
                )}
                <div className="demo-sheet-spacer" />
                <button
                  type="button"
                  className="demo-sheet-btn"
                  onClick={() => setRenamingWindowId(null)}
                >
                  Cancel
                </button>
                <button
                  type="button"
                  className="demo-sheet-btn demo-sheet-btn--primary"
                  onClick={() => saveRename(renameDraft)}
                >
                  Save
                </button>
              </div>
            </div>
          </div>
        )}

        {/* New / Edit Shelf Sheet */}
        {shelfModal && (
          <div className="demo-sheet-backdrop" onClick={() => setShelfModal(null)}>
            <div className="demo-sheet" onClick={(e) => e.stopPropagation()}>
              <h4>{shelfModal.mode === 'create' ? 'New Shelf' : 'Edit Shelf'}</h4>
              <label className="demo-sheet-label">
                <span>Name</span>
                <input
                  autoFocus
                  type="text"
                  value={shelfNameDraft}
                  onChange={(e) => setShelfNameDraft(e.target.value)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter') saveShelf()
                    if (e.key === 'Escape') setShelfModal(null)
                  }}
                  placeholder="e.g. Client A, Deep Work, Launch"
                />
              </label>
              <div className="demo-sheet-label">
                <span>Color</span>
                <div className="demo-sheet-swatches">
                  {ACCENT_PRESETS.map((preset) => (
                    <button
                      key={preset.id}
                      type="button"
                      className={`demo-sheet-swatch ${shelfColorDraft.toLowerCase() === preset.hex.toLowerCase() ? 'is-active' : ''}`}
                      style={{ background: preset.hex }}
                      onClick={() => setShelfColorDraft(preset.hex)}
                      title={preset.name}
                    />
                  ))}
                </div>
              </div>
              <div className="demo-sheet-label">
                <span>Icon</span>
                <div className="demo-sheet-glyphs">
                  {SHELF_GLYPHS.map((glyph) => (
                    <button
                      key={glyph}
                      type="button"
                      className={`demo-sheet-glyph ${shelfGlyphDraft === glyph ? 'is-active' : ''}`}
                      style={
                        shelfGlyphDraft === glyph
                          ? { background: shelfColorDraft, color: '#fff' }
                          : undefined
                      }
                      onClick={() => setShelfGlyphDraft(glyph)}
                    >
                      <ShelfGlyph glyph={glyph} />
                    </button>
                  ))}
                </div>
              </div>
              <div className="demo-sheet-actions">
                <div className="demo-sheet-spacer" />
                <button
                  type="button"
                  className="demo-sheet-btn"
                  onClick={() => setShelfModal(null)}
                >
                  Cancel
                </button>
                <button
                  type="button"
                  className="demo-sheet-btn demo-sheet-btn--primary"
                  onClick={saveShelf}
                >
                  {shelfModal.mode === 'create' ? 'Create Shelf' : 'Save Changes'}
                </button>
              </div>
            </div>
          </div>
        )}
      </div>

      {/* Controls Bar */}
      <div className="demo-controls" aria-label="Customize preview">
        <div className="demo-control-group">
          <span className="demo-control-label">Theme</span>
          <div className="demo-pill-toggle">
            <button
              type="button"
              className={theme === 'dark' ? 'is-active' : ''}
              onClick={() => setTheme('dark')}
            >
              Dark
            </button>
            <button
              type="button"
              className={theme === 'light' ? 'is-active' : ''}
              onClick={() => setTheme('light')}
            >
              Light
            </button>
          </div>
        </div>

        <div className="demo-control-group">
          <span className="demo-control-label">Edge</span>
          <div className="demo-pill-toggle">
            <button
              type="button"
              className={edge === 'left' ? 'is-active' : ''}
              onClick={() => setEdge('left')}
            >
              Left
            </button>
            <button
              type="button"
              className={edge === 'right' ? 'is-active' : ''}
              onClick={() => setEdge('right')}
            >
              Right
            </button>
          </div>
        </div>

        <div className="demo-control-group">
          <span className="demo-control-label">Density</span>
          <div className="demo-pill-toggle">
            <button
              type="button"
              className={density === 'compact' ? 'is-active' : ''}
              onClick={() => setDensity('compact')}
            >
              Compact
            </button>
            <button
              type="button"
              className={density === 'comfortable' ? 'is-active' : ''}
              onClick={() => setDensity('comfortable')}
            >
              Comfortable
            </button>
          </div>
        </div>

        <div className="demo-control-group">
          <span className="demo-control-label">Thumbnails</span>
          <div className="demo-pill-toggle">
            <button
              type="button"
              className={!showThumbnails ? 'is-active' : ''}
              onClick={() => setShowThumbnails(false)}
            >
              Off
            </button>
            <button
              type="button"
              className={showThumbnails ? 'is-active' : ''}
              onClick={() => setShowThumbnails(true)}
            >
              On
            </button>
          </div>
        </div>

        <div className="demo-control-group demo-control-group--accents">
          <span className="demo-control-label">Accent</span>
          <div className="demo-swatches" role="radiogroup" aria-label="Accent color presets">
            {ACCENT_PRESETS.map((preset) => (
              <button
                key={preset.id}
                type="button"
                role="radio"
                aria-checked={accentHex === preset.hex}
                aria-label={preset.name}
                title={preset.name}
                className={`demo-swatch ${accentHex === preset.hex ? 'is-active' : ''}`}
                style={{ background: preset.hex }}
                onClick={() => onAccentChange(preset.hex)}
              />
            ))}
          </div>
        </div>
      </div>
    </div>
  )
}
