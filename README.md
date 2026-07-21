# KDE AI Usage Visualizer

**Plasma 6 panel widget** for your AI coding-plan quotas — live meters, not screenshots.

> KDE · Plasma 6 · plasmoid · AI usage · coding plan · quota · rate limit · tokens · Z.ai · MiniMax · Claude · Codex · Antigravity · OpenCode · OpenAI · Anthropic · GLM · capsule bar · system tray alternative · Linux desktop

---

### Why this exists

Most quota tools are macOS-only or miss the APIs you actually use. This one is **native KDE Plasma 6**: panel widget, popup cards, themes, and providers others skip (**Z.ai**, **MiniMax**, **Antigravity**, **OpenCode**) plus **Codex** / **Claude** via local CLI.

| Panel | Popup |
|-------|--------|
| Bar · circle · text · ASCII | Cards · dense · circle grid · ASCII dashboard |
| Auto-fit size by style | Color palettes (pastel, neon, ocean…) |

**Providers:** Z.ai · MiniMax · Codex · Claude Code · Antigravity (`agy`) · OpenCode  

**Auth styles:** API keys · CLI session · local language-server · browser cookie  

---

### Install (Plasma 6)

```bash
git clone https://github.com/Mfarro1522/kde-ai-usage-visualizer.git
cd kde-ai-usage-visualizer
./scripts/install.sh --deps-only   # distro packages
./scripts/install.sh               # user install → ~/.local
# or: ./scripts/install.sh --system
```

1. Restart Plasma (`plasmashell --replace &` or log out/in)  
2. **Add Widgets** → search **AI Usage** / **Uso de IA**  
3. **Configure** → enable providers + keys / CLI  

User install needs QML path once (script writes it):

```bash
# already done by install.sh for ~/.local
# ~/.config/environment.d/qml-planfuel.conf
```

---

### Keywords / discoverability

`KDE` `Plasma 6` `plasmoid` `panel widget` `AI coding plan` `usage meter` `quota tracker`  
`Z.ai` `GLM` `MiniMax` `Claude Code` `OpenAI Codex` `Antigravity` `OpenCode`  
`rate limits` `5-hour window` `weekly quota` `Linux` `Arch` `CachyOS` `Fedora` `Kubuntu`

---

### License

- **Source code** (`.cpp`, `.h`, `.qml`, scripts, build): **MIT** — see [LICENSE](LICENSE).
- **UI assets** (themes, original graphics): **CC-BY-SA 4.0**.
- **Brand logos** in `resources/` are trademarks of their owners, used for
  identification only. See [NOTICE](NOTICE) for the full statement.

Not affiliated with or endorsed by Anthropic, OpenAI, Google, Z.ai,
MiniMax or OpenCode.
