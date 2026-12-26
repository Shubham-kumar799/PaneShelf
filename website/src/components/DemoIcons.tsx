import type { DemoShelf } from '../data/paneshelfData'

export function SidebarEdgeIcon({ edge }: { edge: 'left' | 'right' }) {
  return (
    <svg width="13" height="13" viewBox="0 0 16 16" fill="none" aria-hidden="true">
      <rect x="1.8" y="2.5" width="12.4" height="11" rx="2" stroke="currentColor" strokeWidth="1.35" />
      {edge === 'left' ? (
        <path d="M5.6 2.5v11" stroke="currentColor" strokeWidth="1.35" />
      ) : (
        <path d="M10.4 2.5v11" stroke="currentColor" strokeWidth="1.35" />
      )}
    </svg>
  )
}

export function PlusIcon() {
  return (
    <svg width="13" height="13" viewBox="0 0 16 16" fill="none" aria-hidden="true">
      <path d="M8 3.25v9.5M3.25 8h9.5" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" />
    </svg>
  )
}

export function PinIcon({ pinned }: { pinned: boolean }) {
  return (
    <svg width="13" height="13" viewBox="0 0 16 16" fill="none" aria-hidden="true">
      <path
        d="M9.8 2.2 13.8 6.2l-1.3 1.3-1-.2-2.4 2.4.2 1.8-1.2 1.2-2.2-2.2-2.8 2.8-.7-.7 2.8-2.8-2.2-2.2 1.2-1.2 1.8.2 2.4-2.4-.2-1 1.3-1.3Z"
        fill={pinned ? 'currentColor' : 'none'}
        stroke="currentColor"
        strokeWidth="1.2"
        strokeLinejoin="round"
      />
      {!pinned && (
        <path d="M2.5 2.5 13.5 13.5" stroke="currentColor" strokeWidth="1.25" strokeLinecap="round" />
      )}
    </svg>
  )
}

/** Proper toothed gear/cog icon (SF Symbol `gearshape` equivalent) */
export function GearIcon() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path
        d="M12 15.2a3.2 3.2 0 1 0 0-6.4 3.2 3.2 0 0 0 0 6.4Z"
        stroke="currentColor"
        strokeWidth="1.8"
      />
      <path
        d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.85 1 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1Z"
        stroke="currentColor"
        strokeWidth="1.65"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  )
}

export function TrayMoveIcon() {
  return (
    <svg width="11.5" height="11.5" viewBox="0 0 16 16" fill="none" aria-hidden="true">
      <path d="M8 2.2v6.3m0 0-2.2-2.2M8 8.5l2.2-2.2" stroke="currentColor" strokeWidth="1.4" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M2.2 9.4v2.6a1.5 1.5 0 0 0 1.5 1.5h8.6a1.5 1.5 0 0 0 1.5-1.5V9.4" stroke="currentColor" strokeWidth="1.35" strokeLinecap="round" />
    </svg>
  )
}

export function PencilIcon() {
  return (
    <svg width="11" height="11" viewBox="0 0 16 16" fill="none" aria-hidden="true">
      <path d="M11.3 2.4a1.4 1.4 0 0 1 2 2L5.5 12.2 2.8 13l.8-2.7 7.7-7.9Z" stroke="currentColor" strokeWidth="1.35" strokeLinejoin="round" />
    </svg>
  )
}

export function EllipsisIcon() {
  return (
    <svg width="12" height="12" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
      <circle cx="3.5" cy="8" r="1.25" />
      <circle cx="8" cy="8" r="1.25" />
      <circle cx="12.5" cy="8" r="1.25" />
    </svg>
  )
}

export function RefreshIcon() {
  return (
    <svg width="12" height="12" viewBox="0 0 16 16" fill="none" aria-hidden="true">
      <path
        d="M13 8a5 5 0 1 1-1.35-3.42M13 2.5v2.6h-2.6"
        stroke="currentColor"
        strokeWidth="1.4"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  )
}

export function OtherWindowsIcon() {
  return (
    <svg width="12" height="12" viewBox="0 0 16 16" fill="none" aria-hidden="true">
      <path d="M8 2.2 13.5 5 8 7.8 2.5 5 8 2.2Z" stroke="currentColor" strokeWidth="1.25" strokeLinejoin="round" />
      <path d="m2.5 8 5.5 2.8L13.5 8" stroke="currentColor" strokeWidth="1.25" strokeLinecap="round" strokeLinejoin="round" />
      <path d="m2.5 11 5.5 2.8L13.5 11" stroke="currentColor" strokeWidth="1.25" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  )
}

export function ChevronIcon() {
  return (
    <svg width="10" height="10" viewBox="0 0 12 12" fill="none" aria-hidden="true">
      <path
        d="M2.5 4.25 6 7.75l3.5-3.5"
        stroke="currentColor"
        strokeWidth="1.75"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  )
}

export function ShelfGlyph({ glyph }: { glyph: DemoShelf['glyph'] }) {
  switch (glyph) {
    case 'build':
      return (
        <svg width="11" height="11" viewBox="0 0 16 16" fill="none" aria-hidden="true">
          <path
            d="M9.5 2.5a3.5 3.5 0 0 0-3.3 4.6L2.5 10.8a1.5 1.5 0 0 0 2.1 2.1l3.7-3.7A3.5 3.5 0 0 0 13 5.5l-2 2-2-2 2-2c-.5-.6-.9-1-1.5-1Z"
            fill="currentColor"
          />
        </svg>
      )
    case 'design':
      return (
        <svg width="11" height="11" viewBox="0 0 16 16" fill="none" aria-hidden="true">
          <path
            d="M11.6 2.2a1.6 1.6 0 0 1 2.2 2.2L6.6 11.6 3 13l1.4-3.6 7.2-7.2Z"
            fill="currentColor"
          />
        </svg>
      )
    case 'comms':
      return (
        <svg width="11" height="11" viewBox="0 0 16 16" fill="none" aria-hidden="true">
          <path
            d="M2.5 3.5A1.5 1.5 0 0 1 4 2h8a1.5 1.5 0 0 1 1.5 1.5v6A1.5 1.5 0 0 1 12 11H7l-3.2 2.6A.5.5 0 0 1 3 13.2V11h-.5A1.5 1.5 0 0 1 1 9.5v-6Z"
            fill="currentColor"
          />
        </svg>
      )
    case 'star':
      return (
        <svg width="11" height="11" viewBox="0 0 16 16" fill="currentColor" aria-hidden="true">
          <path d="m8 1.6 1.9 3.9 4.3.6-3.1 3 .7 4.3L8 11.4l-3.8 2 .7-4.3-3.1-3 4.3-.6L8 1.6Z" />
        </svg>
      )
    case 'terminal':
      return (
        <svg width="11" height="11" viewBox="0 0 16 16" fill="none" aria-hidden="true">
          <path d="m3 4.5 3.5 3.5L3 11.5M8.2 11.5H13" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" />
        </svg>
      )
    case 'globe':
      return (
        <svg width="11" height="11" viewBox="0 0 16 16" fill="none" aria-hidden="true">
          <circle cx="8" cy="8" r="5.5" stroke="currentColor" strokeWidth="1.4" />
          <ellipse cx="8" cy="8" rx="2.6" ry="5.5" stroke="currentColor" strokeWidth="1.2" />
          <path d="M2.6 8h10.8" stroke="currentColor" strokeWidth="1.2" />
        </svg>
      )
  }
}
