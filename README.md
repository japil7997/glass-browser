<p align="center"><img src="docs/icon.png" width="120" alt="Glass Browser"></p>
<h1 align="center">Glass Browser</h1>
<p align="center">A tiny Safari-style browser for Windows — <b>under 5 MB</b>, built with Rust + Tauri 2.<br>5MB도 안 되는 사파리 스타일 초경량 브라우저 (Rust + Tauri)</p>
<p align="center">
  <a href="../../releases/latest"><b>⬇ Download / 다운로드</b></a> ·
  <a href="LICENSE">MIT</a>
</p>

## Features / 기능
- 🗂 **Tabs** — new tab, switch, close; right-click → *open link in new window* opens a **background tab** (you stay on the current page)
- ⭐ **Bookmarks** · 🕘 **History** · ⬇ **Downloads**
- 🔑 **Password manager** — save & autofill; encrypted with AES-256-GCM, key stored in the OS keychain
- 🍎 **Safari-like UI** — translucent toolbar, domain-only address bar, favicon tabs, sidebar, automatic dark mode
- 🪶 **Tiny** — ~4.5 MB portable `.exe` (uses the system WebView2, no bundled Chromium)

## Install / 설치 (Windows 10/11)
Grab `GlassBrowser.exe` (portable) or the `-setup.exe` from **[Releases](../../releases/latest)**.
Not code-signed yet, so SmartScreen may warn: *More info → Run anyway*.

## Build
```
npm install
npm run icon      # once
npm run dev       # or: npm run build
```
Requires Rust, Node.js and (on Windows) Visual Studio Build Tools. Pushing to `main` also builds the Windows exe on GitHub Actions.

## Layout
- `src/index.html` — whole UI (vanilla JS)
- `src-tauri/src/main.rs` — window/tab layout, storage, commands
- `src-tauri/src/inject.js` — password detection/autofill injected into pages
- `src-tauri/capabilities` — remote pages may only call `save_cred`, `get_creds`, `visit`, `tab_new`

## Status / 상태
Early hobby project. No extensions, sync or master password yet — **don't rely on it for critical accounts**. Windows is the only tested target. Issues and PRs welcome!

## Roadmap
Keyboard shortcuts (Ctrl+T/W) · master password · private mode · password export · find-in-page

## iOS (sideload)
`ios/` contains a native SwiftUI + WKWebView version (tabs, bookmarks, history, downloads, Keychain passwords, 7 languages). The CI builds an **unsigned `.ipa`** (Releases → `ios-v…`). Install it with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io) using a free Apple ID (re-sign every 7 days).
