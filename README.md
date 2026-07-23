# KDE AI Usage Visualizer

**Plasma 6 panel widget** for your AI coding-plan quotas — live meters, not screenshots.

> KDE · Plasma 6 · plasmoid · AI usage · coding plan · quota · rate limit · tokens · Z.ai · MiniMax · Claude · Codex · Antigravity · OpenCode · OpenAI · Anthropic · GLM · capsule bar · system tray alternative · Linux desktop

[![License: MIT](https://img.shields.io/badge/code-MIT-blue.svg)](LICENSE)
[![UI: CC-BY-SA 4.0](https://img.shields.io/badge/ui_assets-CC--BY--SA_4.0-green.svg)](NOTICE)
[![Plasma 6](https://img.shields.io/badge/Plasma-6-1d99f3.svg)](https://kde.org/plasma-desktop)
[![Tests](https://img.shields.io/badge/tests-10%20passing-brightgreen)](#tests)

---

## Why this exists

Most quota tools are macOS-only or miss the APIs you actually use. This one is **native KDE Plasma 6**: panel widget, popup cards, themes, and the providers others skip (**Z.ai**, **MiniMax**, **Antigravity**, **OpenCode**) plus **Codex** / **Claude** via local CLI.

| Panel | Popup |
|-------|--------|
| Bar · circle · text · ASCII | Cards · dense · circle grid · ASCII dashboard |
| Auto-fit size by style | Color palettes (pastel, neon, ocean…) |

**Providers:** Z.ai · MiniMax · Codex · Claude Code · Antigravity (`agy`) · OpenCode

**Auth styles:** API keys · CLI session · local language-server · browser cookie

---

## Install

### From source (any Plasma 6 distro)

```bash
git clone https://github.com/mfarro1522/kde-ai-usage-visualizer.git
cd kde-ai-usage-visualizer
./scripts/install.sh --deps-only   # distro packages
./scripts/install.sh               # user install → ~/.local
# or: ./scripts/install.sh --system
```

1. Restart Plasma (`plasmashell --replace &` or log out/in)
2. **Add Widgets** → search **AI Usage** / **Uso de IA**
3. **Configure** → enable providers + keys / CLI

User installs need the QML import path set once (the installer writes it for you):

```bash
# ~/.config/environment.d/qml-planfuel.conf
# (already done by install.sh for ~/.local)
```

### Provider setup

| Provider | What you need | Where to get it |
|----------|---------------|-----------------|
| **Z.ai** | API key (raw token) | https://z.ai/ → Coding Plan dashboard |
| **MiniMax** | API key (`sk-cp-…`) | https://platform.minimaxi.com/ → Token Plan |
| **Codex** | `codex` CLI installed + signed in | https://github.com/openai/codex |
| **Claude** | `claude` CLI installed + signed in | https://claude.ai/code |
| **Antigravity** | `agy` running (reads local LSP) | https://antigravity.google.com/ |
| **OpenCode** | Browser cookie or workspace ID | https://opencode.ai/ → sign in, copy `Cookie:` header |

Providers without credentials stay disabled and never appear in the panel.

---

## Privacy & data handling

This widget talks directly to your AI providers — no proxy, no telemetry, no
third-party endpoints. What goes where:

| What | Where it's stored | Who reads it |
|------|-------------------|--------------|
| API keys (Z.ai, MiniMax) | `~/.config/aiusage/plasmoid.conf`, **mode `0600`** | Only the plasmoid, only on your machine |
| OpenCode cookie / workspace ID | Same file, same perms | Same |
| Codex / Claude auth | Reused from `~/.codex/auth.json`, `~/.claude/.credentials.json` | The CLI itself manages it; we don't write it |
| Antigravity token | Read from the local `agy` process via `ps` | Not stored by the widget |

**Network behavior:**
- Z.ai, MiniMax, OpenCode: HTTPS direct, **system proxy disabled** for credential-bearing requests, **no redirects followed**.
- Codex, Claude: subprocess JSON-RPC / PTY, no network from the widget itself.
- Antigravity: HTTPS to `127.0.0.1:<port>` only (the local language server), TLS verify relaxed because the server is self-signed on loopback.

**Known limitations** (see [docs/SEGURIDAD_AUDITORIA.md](docs/SEGURIDAD_AUDITORIA.md) for the full audit):
- Credentials are stored in a config file with restrictive `0600` permissions, **not** in KWallet yet. KWallet integration is tracked in [the roadmap](docs/PLAN_PUBLICACION.md).
- The Antigravity CSRF token is visible to other local users via `ps`. Do **not** use Antigravity on a shared multi-user machine without `hidepid=2`.

To wipe all stored credentials:
```bash
rm -f ~/.config/aiusage/plasmoid.conf
```

---

## Build from source (manual)

```bash
cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=~/.local
cmake --build build -j"$(nproc)"
cmake --install build
```

### <a name="tests"></a>Tests

```bash
cmake -B build && cmake --build build
ctest --test-dir build --output-on-failure
```

The test suite covers the JSON parsers of the HTTP-based providers
(Z.ai and MiniMax) with fixtures including malformed payloads and
out-of-range values. Codex/Claude/Antigravity parsers are exercised
at runtime via the CLIs themselves.

---

## Configuration reference

Open **Configure** from the widget context menu. All options live in two tabs:

**Providers** — scannable status rows (icon, name, auth method, status, enable switch) with an expandable credential editor (explicit **Save / Cancel**), refresh interval (1 / 3 / 5 / 15 min), and a re-detect button.

**Appearance** — the main choices first: **color source** (brand / palette / system highlight), **panel shape** (bar / ring / icon), **density** (comfortable / compact), show percent/icon, with a **live preview of the real panel widget**. A collapsible **Advanced** section exposes palettes, exact widths/thicknesses, ASCII width, borders, corner radius and the legacy popup layouts.

Configurable keys are documented in [`contents/config/main.xml`](contents/config/main.xml).

### Popup layouts

- **Summary + detail** (`overview`, default for new installs) — an aggregate sync-health header, a "tightest quota" card, an accessible provider tab selector, and one provider detailed at a time.
- Legacy layouts (**Cards**, **Dense cards**, **Compact list**, **Circle grid**, **ASCII dashboard**) remain selectable under Appearance → Advanced.

## Localization

The widget uses KDE's `i18n()` flow. Strings live in the QML/C++ sources; a
Spanish catalog seed is at [`po/es/aiusage.po`](po/es/aiusage.po) and the
extraction script at [`Messages.sh`](Messages.sh). To regenerate the catalog
template under KDE's tooling, run `Messages.sh` then `msgmerge` the existing
`.po` files against the produced `.pot`. See
[docs/UI_STATE_MATRIX.md](docs/UI_STATE_MATRIX.md) for the visual test matrix.

---

## What's new (UI redesign)

The 0.4 cycle ships a full UI/UX redesign driven by
[PLAN_REDISENO_UI_KDE.md](PLAN_REDISENO_UI_KDE.md):

- **Adaptive panel indicator** that surfaces the *tightest* limit (not an
  arbitrary window), adapts to panel orientation/size, and communicates every
  state without colour-only cues.
- **Summary-first popup** answering "which quota is closest to running out?"
  before any detail, with conservative freshness ("synced now" is never shown
  when only one of several providers updated).
- **Native controls** throughout — no hand-rolled translucent buttons that
  clash with non-glassy themes.
- **Theme-agnostic tokens**: text/background colours come from Kirigami semantic
  roles; brand colour is a signal (icon/dot/ring/bar), never the primary text
  colour. Works across Breeze light/dark, translucent, opaque and high-contrast.

See the [Changelog](CHANGELOG.md) for the full list.

---

## Troubleshooting

**Widget doesn't appear after install**
- Re-login or `killall plasmashell && plasmashell --replace &`
- For `~/.local` installs, verify `~/.config/environment.d/qml-planfuel.conf` exists
- Run `kpackagetool6 --type Plasma/Applet -l` to confirm it's registered

**Provider shows "Not configured" / "setup needed"**
- Z.ai / MiniMax: open Settings, paste the API key, press Tab (saves on focus loss)
- Codex / Claude: make sure the CLI is on `PATH` and signed in (`codex login` / open `claude` once)
- Antigravity: the `agy` app must be running
- OpenCode: paste the full `Cookie:` header from your signed-in browser session

**Codex CLI exited early**
- Run `codex login` and confirm `~/.codex/auth.json` exists
- Try `codex -s read-only -a untrusted app-server` manually — if it prints JSON, the widget should work

**Antigravity shows no data**
- Check the `agy` process is running: `ps -ax | grep language_server`
- Install `lsof` if missing (used to resolve the listening port)

**OpenCode cookie stopped working**
- Cookies expire; re-copy from opencode.ai → Settings → Cookies
- Or set the workspace ID manually (`wrk_…`) to skip cookie lookup

**API key / cookie leaked or rotated**
- Remove `~/.config/aiusage/plasmoid.conf` and re-enter credentials
- For OpenCode specifically: invalidate the session from opencode.ai → Settings → Sessions

---

## FAQ

**Will it work on Plasma 5?**
No. Plasma 6 + Qt 6.5+ are required. The QML imports PlasmaComponents 3 and Kirigami from the Plasma 6 stack.

**Does it send my usage data anywhere?**
No. No analytics, no crash reporting, no telemetry. The only outbound requests are to your AI providers, and they carry only your credentials to fetch your own quota.

**Will my API keys be safe?**
They are stored at `0600` permissions, which stops other users and most accidental leaks. They are **not** in KWallet yet — if that's a hard requirement for you, wait for [roadmap item 3.1](docs/PLAN_PUBLICACION.md).

**Can I add my own provider?**
Not yet via plugin. The architecture (`HttpProvider` base, `CliProvider` pattern) is documented in [`docs/ROADMAP.md`](docs/ROADMAP.md); PRs welcome.

**Why does it need PTY / QProcess?**
Claude Code and Codex don't expose a public HTTP API for rate limits. We reuse the session the CLI already authenticated locally (in `~/.codex` / `~/.claude`).

**Is this affiliated with Anthropic / OpenAI / Google / Z.ai / MiniMax / OpenCode?**
No. See [NOTICE](NOTICE) — brand icons are used for identification only.

---

## Keywords / discoverability

`KDE` `Plasma 6` `plasmoid` `panel widget` `AI coding plan` `usage meter` `quota tracker`
`Z.ai` `GLM` `MiniMax` `Claude Code` `OpenAI Codex` `Antigravity` `OpenCode`
`rate limits` `5-hour window` `weekly quota` `Linux` `Arch` `CachyOS` `Fedora` `Kubuntu`

---

## Contributing

Issues and PRs at <https://github.com/Mfarro1522/kde-ai-usage-visualizer>.

For the publication roadmap and current status, see
[docs/PLAN_PUBLICACION.md](docs/PLAN_PUBLICACION.md).

To report a security issue, see [SECURITY guidelines in the audit doc](docs/SEGURIDAD_AUDITORIA.md)
or open a private GitHub security advisory.

---

## License

- **Source code** (`.cpp`, `.h`, `.qml`, scripts, build): **MIT** — see [LICENSE](LICENSE).
- **UI assets** (themes, original graphics): **CC-BY-SA 4.0**.
- **Brand logos** in `resources/` are trademarks of their owners, used for
  identification only. See [NOTICE](NOTICE) for the full statement.

Not affiliated with or endorsed by Anthropic, OpenAI, Google, Z.ai,
MiniMax or OpenCode.
