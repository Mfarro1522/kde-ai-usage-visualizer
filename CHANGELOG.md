# Changelog

All notable changes to **KDE AI Usage Visualizer** are documented here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

For the publication roadmap across phases, see [docs/PLAN_PUBLICACION.md](docs/PLAN_PUBLICACION.md).

## [Unreleased]

## [0.5.1] — 2026-12-27

### Changed
- **Windows:** the windows are drawn by the CPU instead of Direct3D. Memory after
  opening the popup and the settings goes from about 120 MB to 30 MB.

## [0.5.0] — 2026-12-27

### Added — Windows
- **Windows 10/11 tray application** (`windows/`) in the same repository, sharing
  the providers, popup, settings pages and translations with the plasmoid. See
  [windows/README.md](windows/README.md).
- `src/platform/`: one interface with a Linux and a Windows implementation for
  everything OS-specific (executable checks, credential storage, process and port
  discovery, PTY).
- `PopupContent.qml`: the popup body, extracted from `main.qml` so that both hosts
  use the same file.
- `test_shim`, which runs on Linux too and fails when shared QML uses something the
  Windows build does not have.
- [AGENTS.md](AGENTS.md), with what each path affects and how to verify it.

### Added — Installation and updates
- **One-line installers** for Linux (`install.sh`) and Windows (`install.ps1`) that
  download a prebuilt package from GitHub Releases and verify its SHA-256. On Linux
  they fall back to building from source when the distro's Qt does not match.
- **Update button** in the popup and in the settings page, on both systems. It
  appears when there is a newer release, which is checked once a day; nothing is
  installed without pressing it.
- GitHub Actions: `ci.yml` builds and tests both systems, and `release.yml`
  publishes a version when a `vX.Y.Z` tag is pushed.

### Fixed
- **Codex** exited immediately with Codex CLI 0.180, which no longer accepts
  `-a untrusted`. The flag was not needed and is gone.
- The popup header said "1 failed" regardless of how many providers failed.
- Claude now explains what to do when the CLI refuses to start in an untrusted
  folder.
- Completed the Spanish translation.

### Added — UI/UX redesign (Phases 0–8 of PLAN_REDISENO_UI_KDE.md)
- **Adaptive panel indicator** (`PanelQuotaIndicator`) showing the *tightest*
  limit of the selected provider, with the percentage integrated inside the
  ring when space allows, icon-only fallback on narrow/vertical panels, and a
  rich tooltip. State (loading/error/stale/no-data) is conveyed with icons +
  a badge, never colour alone.
- **Popup "summary + detail" layout** (`overview`, default for fresh installs):
  an aggregate sync-health header, a prominent "which quota is tightest?"
  card, an accessible provider tab selector, and a focused detail view with a
  large ring of the provider's tightest window. Replaces the wall of cards.
- **Native footer** replacing the custom GlassButton: Refresh + Configure use
  real Plasma buttons; Refresh is disabled while a cycle runs.
- **Refresh-busy signal** on `ProviderRegistry` (`refreshBusy`) driven by real
  Loading-state transitions, so the UI no longer guesses with timers.
- **Redesigned Providers page**: scannable status rows (icon, name, auth chip,
  status, enable switch) with an expandable credential editor using explicit
  Save/Cancel instead of focus-loss auto-save.
- **Redesigned Appearance page**: main decisions (color source, panel shape,
  density, show percent/icon) first, with a **live preview using the real
  panel component**; low-level tweaks moved to a collapsible "Advanced".
- **Persistent provider selection** (`selected_provider`) with safe fallback.
- **Spanish translation catalog** (`po/es/aiusage.po`, 104 strings) and
  `Messages.sh` for KDE i18n extraction.
- **Pure UI-model helpers** (`UsageUiModel.js`) with 15 unit tests for the
  aggregate logic (tightest, freshness, selection, severity, …).
- **Visual tokens** (`UiTokens.qml`) centralising Kirigami-derived spacing,
  radii, breakpoints, animation timing and semantic colour roles — no
  hardcoded hex for text or background.

### Changed
- `expanded_style` default is now `overview` for fresh installs; existing
  installs keep their saved layout. Legacy cards/dense/list/circles/ascii
  remain selectable under Appearance → Advanced.
- Density (`ui_density`) is now a first-class choice; `expanded_dense` maps to
  it and is kept for compatibility.
- Removed non-translatable string concatenations (`"% left"`) in favour of
  full `i18n("%1% left", …)` phrases.

### Migration
- `appearance_preset_version` gates conservative migration: existing installs
  keep their saved values; only truly fresh installs get the curated preset.
- **"Updated Xm ago" hint** in the popup card, sourced from the snapshot
  timestamp, so the user can tell whether the number is fresh or carried
  over.

### Changed
- **QFileSystemWatcher replaces the 1.5s poll** — the registry now watches
  the settings directory for changes written by the Settings dialog (a
  separate process) and refreshes within ~200ms, instead of polling every
  1.5s indefinitely. Lower idle CPU, faster reaction to credential edits.
- **QLoggingCategory `ai.usage`** replaces raw `qDebug()` calls in Z.ai
  and MiniMax providers. Debug chatter (`parsed N limits`) is silenced in
  release builds by default; warnings still surface normally. Filter via
  `QT_LOGGING_RULES="ai.usage.debug=false"`.

### Removed
- **Dead code in Codex and OpenCode providers** — redundant variable
  `ok` and unreachable `workspaceId+cookie` branch that could never fire
  because the cookie-present path above it always returns.

## [0.3.0] — 2026-07-21

### Changed
- **Namespace renamed** from `org.kde.cuotas` to
  `io.github.mfarro1522.aiusage`. The `org.kde.*` namespace is reserved
  for official KDE projects and would be rejected in KDE Store review.
  Affected identifiers:
  - Plasmoid `Id`
  - QML module (`import io.github.mfarro1522.aiusage`)
  - CMake target (`aiusage_qmlplugin`)
  - Install paths under `share/plasma/plasmoids/…` and `lib/qt6/qml/…`
  - QSettings organization name (`kde-cuotas` → `aiusage`). The config
    file now lives at `~/.config/aiusage/plasmoid.conf`. Existing users
    with the old file need to re-enter credentials once.

### Added
- **Project icon** — custom SVG gauge icon installed under the hicolor
  theme (32/48/64/128/scalable), replacing the generic
  `preferences-system-network`.
- **AppStream metainfo** (`io.github.mfarro1522.aiusage.metainfo.xml`)
  with description, keywords, categories, releases and content rating,
  installed to `share/metainfo/`. Required for Discover / KDE Store.
  Validates clean with `appstreamcli validate --pedantic`.
- **`NOTICE` file** documenting:
  - Dual licensing: source code MIT, UI assets CC-BY-SA 4.0.
  - Trademark disclaimer for brand logos (Anthropic / Claude, OpenAI /
    Codex, Google / Antigravity, Z.ai / GLM, MiniMax, OpenCode) — used
    for identification only, no affiliation.
  - Credits to CodexBar and KDECodexBar as architectural references.
- **`docs/PLAN_PUBLICACION.md`** — full publication roadmap
  (5 phases, naming conventions, decisions log).
- **`CHANGELOG.md`** in Keep a Changelog format with releases
  0.1.0 / 0.2.0 / 0.3.0.
- **Unit tests** for the JSON parsers of Z.ai and MiniMax providers
  (`tests/test_parsers.cpp`, 8 cases including malformed payloads and
  out-of-range clamping). `enable_testing()` is wired conditionally on
  `Qt6Test_FOUND`; `ctest` reports 2/2 passing (parser tests + the
  automatic KDE appstream metainfo test).
- **`scripts/package-plasmoid.sh`** — generates a Discover/KDE Store
  compatible tarball (`dist/io.github.mfarro1522.aiusage-<version>.tar.gz`)
  plus a standalone copy of the metainfo. Verifiable via `kpackagetool6 -i`.
- **README** expanded with badges, per-provider setup table, dedicated
  Privacy & data handling section, Troubleshooting, and FAQ.
- `BugUrl` field to plasmoid metadata.

## [0.2.0] — 2026-07-11

### Added
- **Multi-provider support**: Z.ai, MiniMax, Codex (OpenAI), Claude Code,
  Antigravity (`agy`), OpenCode — with per-provider enable/disable and
  soft failure for unavailable providers.
- **Appearance system** for both the panel and the popup:
  - Panel styles: bar, circle, text, ASCII / blocks / dots / braille.
  - Popup views: cards, dense list, circle grid, ASCII dashboard.
  - Color modes: brand colors, palette families (pastel, neon, ocean…),
    or follow the Plasma theme.
  - Reset-appearance-defaults button and auto-fit sizing per style.
- **Brand icons** for Claude, Codex, Antigravity, OpenCode with flexible
  path matching.
- **Security audit** (`docs/SEGURIDAD_AUDITORIA.md`) covering all 13
  findings (2 critical, 3 high, 4 medium, 3 low, 2 informational) with
  mitigations applied:
  - C-01: credential storage hardened (file `0600`, dir `0700`).
  - C-02: PATH-hijacking protection via `isExecutableSafe()` (owner /
    writability checks on binary and parent dir).
  - A-01..A-03: TLS verify hardened, CSRF token handling documented,
    redirect + proxy policies applied to credential-bearing requests.
  - M-01..M-04: PTY buffer caps, response size limits, percentage
    clamping, install-script permissions.
  - B-01..B-03: dead-code cleanup, log leakage reduction, public
    function-ID hashes documented.
- **Portable installer** (`scripts/install.sh`) supporting pacman / dnf /
  zypper / apt with `--user`, `--system` and `--deps-only` modes.

## [0.1.0] — 2026-07-11

### Added
- Initial Plasma 6 plasmoid (then named "PlanFuel") for Z.ai and MiniMax
  coding-plan quotas.
- Pure-Qt C++ plugin (`org.kde.cuotas` QML module, later renamed) with
  `HttpProvider` base class and panel + popup UI.

[Unreleased]: https://github.com/mfarro1522/kde-ai-usage-visualizer/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/mfarro1522/kde-ai-usage-visualizer/releases/tag/v0.3.0
[0.2.0]: https://github.com/mfarro1522/kde-ai-usage-visualizer/releases/tag/v0.2.0
[0.1.0]: https://github.com/mfarro1522/kde-ai-usage-visualizer/releases/tag/v0.1.0
