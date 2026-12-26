import { useState } from 'react'
import { AppIcon } from './components/AppIcon'
import { InteractiveDemo } from './components/InteractiveDemo'
import {
  ACCENT_PRESETS,
  FEATURES,
  ISSUES_URL,
  RELEASES_URL,
  REPO_URL,
  SHORTCUTS,
  type FeatureItem,
} from './data/paneshelfData'
import './App.css'

const BUILD_COMMAND = `git clone ${REPO_URL}.git
cd PaneShelf/macos
./scripts/build_app.sh --install --run`

function FeatureIcon({ icon }: { icon: FeatureItem['icon'] }) {
  switch (icon) {
    case 'spaces':
      return (
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <rect x="3" y="4" width="8" height="7" rx="2" stroke="currentColor" strokeWidth="1.7" />
          <rect x="13" y="4" width="8" height="7" rx="2" stroke="currentColor" strokeWidth="1.7" />
          <rect x="3" y="13" width="18" height="7" rx="2" stroke="currentColor" strokeWidth="1.7" />
        </svg>
      )
    case 'shelves':
      return (
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <path d="M4 6.5A2.5 2.5 0 0 1 6.5 4h11A2.5 2.5 0 0 1 20 6.5v11a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 17.5v-11Z" stroke="currentColor" strokeWidth="1.7" />
          <path d="M4 11h16M4 15.5h16" stroke="currentColor" strokeWidth="1.7" />
        </svg>
      )
    case 'sidebar':
      return (
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <rect x="3" y="4" width="18" height="16" rx="3" stroke="currentColor" strokeWidth="1.7" />
          <path d="M9.5 4v16" stroke="currentColor" strokeWidth="1.7" />
          <path d="M5.75 8.5h1.5M5.75 12h1.5M5.75 15.5h1.5" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" />
        </svg>
      )
    case 'rename':
      return (
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <path d="M4 20h4l10.5-10.5a2.1 2.1 0 0 0-3-3L5 17v3Z" stroke="currentColor" strokeWidth="1.7" strokeLinejoin="round" />
          <path d="M13.5 6.5 17.5 10.5" stroke="currentColor" strokeWidth="1.7" />
        </svg>
      )
    case 'thumbnails':
      return (
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <rect x="3" y="5" width="18" height="14" rx="2.5" stroke="currentColor" strokeWidth="1.7" />
          <circle cx="8.5" cy="10" r="1.5" fill="currentColor" />
          <path d="m21 15-4.5-4.5L7 19" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" />
        </svg>
      )
    case 'swift':
      return (
        <svg width="20" height="20" viewBox="0 0 24 24" fill="none" aria-hidden="true">
          <path d="M12 3 4 7v6c0 4.6 3.4 8.2 8 9 4.6-.8 8-4.4 8-9V7l-8-4Z" stroke="currentColor" strokeWidth="1.7" strokeLinejoin="round" />
          <path d="m9 12 2 2 4-4" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" />
        </svg>
      )
  }
}

function GitHubIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
      <path d="M12 2C6.48 2 2 6.58 2 12.23c0 4.52 2.87 8.35 6.84 9.7.5.1.68-.22.68-.49 0-.24-.01-1.04-.01-1.89-2.78.62-3.37-1.2-3.37-1.2-.46-1.18-1.11-1.49-1.11-1.49-.91-.64.07-.62.07-.62 1 .07 1.53 1.05 1.53 1.05.9 1.56 2.35 1.11 2.92.85.09-.66.35-1.11.64-1.37-2.22-.26-4.56-1.14-4.56-5.06 0-1.12.39-2.03 1.03-2.75-.1-.26-.45-1.3.1-2.71 0 0 .84-.27 2.75 1.05a9.35 9.35 0 0 1 5 0c1.91-1.32 2.75-1.05 2.75-1.05.55 1.41.2 2.45.1 2.71.64.72 1.03 1.63 1.03 2.75 0 3.93-2.34 4.8-4.57 5.05.36.32.68.94.68 1.9 0 1.37-.01 2.47-.01 2.81 0 .27.18.59.69.49A10.22 10.22 0 0 0 22 12.23C22 6.58 17.52 2 12 2Z" />
    </svg>
  )
}

function DownloadIcon() {
  return (
    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path d="M12 4v11m0 0-4.5-4.5M12 15l4.5-4.5M5 19.5h14" stroke="currentColor" strokeWidth="1.9" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  )
}

function App() {
  const [accentHex, setAccentHex] = useState<string>(ACCENT_PRESETS[0].hex)
  const [copied, setCopied] = useState(false)

  const handleCopy = async () => {
    try {
      await navigator.clipboard.writeText(BUILD_COMMAND)
      setCopied(true)
      window.setTimeout(() => setCopied(false), 1800)
    } catch {
      setCopied(false)
    }
  }

  return (
    <div className="page">
      <div className="ambient-glow" aria-hidden="true" />

      <header className="navbar">
        <div className="navbar-inner">
          <a href="#" className="brand">
            <AppIcon size={28} />
            <span>PaneShelf</span>
          </a>

          <nav className="nav-links" aria-label="Primary navigation">
            <a href="#features">Features</a>
            <a href="#shortcuts">Shortcuts</a>
            <a href="#install">Install</a>
            <a href="#permissions">Permissions</a>
          </nav>

          <div className="nav-actions">
            <a
              className="btn btn-ghost"
              href={REPO_URL}
              target="_blank"
              rel="noreferrer"
            >
              <GitHubIcon />
              <span>GitHub</span>
            </a>
            <a
              className="btn btn-primary btn-sm"
              href={RELEASES_URL}
              target="_blank"
              rel="noreferrer"
            >
              <DownloadIcon />
              <span>Download</span>
            </a>
          </div>
        </div>
      </header>

      <main>
        <section className="hero">
          <div className="hero-inner">
            <div className="hero-badge">
              <span className="hero-badge-dot" aria-hidden="true" />
              Open Source · macOS 14+ · Native Swift
            </div>

            <h1>
              Every window, every Space,{' '}
              <span className="text-accent">one edge away.</span>
            </h1>

            <p className="hero-subtitle">
              PaneShelf is a lightweight, non-activating macOS sidebar that organizes
              windows across all Spaces and full-screen apps into custom project shelves.
              Built purely in Swift, SwiftUI, and AppKit.
            </p>

            <div className="hero-actions">
              <a
                className="btn btn-primary btn-lg"
                href={RELEASES_URL}
                target="_blank"
                rel="noreferrer"
              >
                <DownloadIcon />
                <span>Download for macOS</span>
              </a>
              <a
                className="btn btn-secondary btn-lg"
                href={REPO_URL}
                target="_blank"
                rel="noreferrer"
              >
                <GitHubIcon />
                <span>View on GitHub</span>
              </a>
            </div>

            <div className="hero-meta">
              <span>MIT License</span>
              <span aria-hidden="true">·</span>
              <span>Universal Binary (arm64 + x86_64)</span>
              <span aria-hidden="true">·</span>
              <span>Zero Electron</span>
              <span aria-hidden="true">·</span>
              <span>Local-Only</span>
            </div>
          </div>

          <div className="demo-container">
            <InteractiveDemo accentHex={accentHex} onAccentChange={setAccentHex} />
          </div>
        </section>

        <section id="features" className="section">
          <div className="section-header">
            <span className="section-kicker">Features</span>
            <h2>Built for multi-Space macOS workflows</h2>
            <p>
              Organize and jump between windows and full-screen Spaces cleanly — without
              cluttering your Dock or fighting window tilers.
            </p>
          </div>

          <div className="features-grid">
            {FEATURES.map((feature) => (
              <article key={feature.id} className="glass-card feature-card">
                <div className="feature-icon">
                  <FeatureIcon icon={feature.icon} />
                </div>
                <h3>{feature.title}</h3>
                <p>{feature.description}</p>
              </article>
            ))}
          </div>
        </section>

        <section id="shortcuts" className="section">
          <div className="section-header">
            <span className="section-kicker">Keyboard Workflow</span>
            <h2>Fast from anywhere, even in full-screen</h2>
            <p>
              Powered by an active <code>CGEventTap</code> and Carbon global hotkeys, with
              native text-editing shortcuts inside Search and sheets.
            </p>
          </div>

          <div className="glass-card shortcuts-card">
            {SHORTCUTS.map((item) => (
              <div key={item.action} className="shortcut-row">
                <div className="shortcut-keys">
                  {item.keys.map((key) => (
                    <kbd key={key}>{key}</kbd>
                  ))}
                </div>
                <div className="shortcut-action">{item.action}</div>
                <div className="shortcut-detail">{item.detail}</div>
              </div>
            ))}
          </div>
        </section>

        <section id="install" className="section">
          <div className="section-header">
            <span className="section-kicker">Install</span>
            <h2>Download the DMG or build in one command</h2>
            <p>
              Requires macOS 14.0 (Sonoma) or newer. Works natively on Apple Silicon and
              Intel Macs.
            </p>
          </div>

          <div className="install-grid">
            <div className="glass-card install-card">
              <div className="install-card-tag">Recommended</div>
              <h3>Direct Download</h3>
              <p>
                Grab the latest universal <code>PaneShelf.dmg</code> from GitHub Releases,
                drag PaneShelf into Applications, and grant Accessibility permission.
              </p>
              <ul className="install-list">
                <li>macOS 14.0 (Sonoma) or newer</li>
                <li>Universal binary (<code>arm64 + x86_64</code>)</li>
                <li>Menu bar app with Launch at Login support</li>
                <li>Automatic in-app updates via Sparkle</li>
                <li>
                  CI-built DMGs are ad-hoc signed — right-click → Open on first launch, or
                  build locally with Xcode signing
                </li>
              </ul>
              <a
                className="btn btn-primary"
                href={RELEASES_URL}
                target="_blank"
                rel="noreferrer"
              >
                <DownloadIcon />
                <span>Download Latest Release</span>
              </a>
            </div>

            <div className="glass-card install-card">
              <div className="install-card-tag install-card-tag--subtle">From Source</div>
              <h3>Build &amp; Install Locally</h3>
              <p>
                Local builds automatically sign with your Xcode certificate when available
                so Accessibility permissions stay intact across rebuilds.
              </p>
              <div className="code-block">
                <div className="code-block-header">
                  <span>Terminal</span>
                  <button type="button" className="copy-btn" onClick={handleCopy}>
                    {copied ? 'Copied!' : 'Copy'}
                  </button>
                </div>
                <pre>
                  <code>{BUILD_COMMAND}</code>
                </pre>
              </div>
            </div>
          </div>
        </section>

        <section id="permissions" className="section">
          <div className="section-header">
            <span className="section-kicker">Permissions &amp; Privacy</span>
            <h2>Minimal permissions, zero telemetry</h2>
            <p>
              PaneShelf runs 100% locally on your Mac. Your window titles, shelves, and
              aliases never leave your machine.
            </p>
          </div>

          <div className="permissions-grid">
            <div className="glass-card permission-card">
              <div className="permission-header">
                <h3>Accessibility</h3>
                <span className="pill pill--required">Required</span>
              </div>
              <p>
                Used to read window titles across Spaces, focus the exact window you pick,
                and close windows from the context menu. Enable PaneShelf in{' '}
                <strong>System Settings → Privacy &amp; Security → Accessibility</strong>.
              </p>
            </div>

            <div className="glass-card permission-card">
              <div className="permission-header">
                <h3>Screen Recording</h3>
                <span className="pill pill--optional">Optional · Off by default</span>
              </div>
              <p>
                Only requested if you opt in to live window preview thumbnails in{' '}
                <strong>Settings → Appearance</strong>. Without it, PaneShelf works fully
                with app icons, titles, and custom aliases.
              </p>
            </div>
          </div>
        </section>
      </main>

      <footer className="footer">
        <div className="footer-inner">
          <div className="footer-brand">
            <AppIcon size={24} />
            <span>PaneShelf</span>
            <span className="footer-copy">· MIT License</span>
          </div>
          <div className="footer-links">
            <a href={REPO_URL} target="_blank" rel="noreferrer">
              GitHub
            </a>
            <a href={RELEASES_URL} target="_blank" rel="noreferrer">
              Releases
            </a>
            <a href={ISSUES_URL} target="_blank" rel="noreferrer">
              Issues
            </a>
          </div>
        </div>
      </footer>
    </div>
  )
}

export default App
