# PlanFuel

> How much coding-plan fuel do you have left?

**PlanFuel** is a **KDE Plasma 6** panel plasmoid that shows remaining usage for your AI coding subscriptions — **Z.ai** and **MiniMax** — with brand-colored capsule bars.

| Panel (compact) | Popup (expanded) |
|-----------------|------------------|
| Icon + bar + % left | Cards per provider, 5h / weekly windows, reset countdown, switch active provider |

---

## Quick install (any Plasma 6 distro)

```bash
git clone https://github.com/Mfarro1522/planfuel.git
cd planfuel
chmod +x scripts/install.sh

# See packages for your distro
./scripts/install.sh --deps-only

# Install build deps (copy/paste what --deps-only printed), then:
./scripts/install.sh            # → ~/.local  (no root)
# or
./scripts/install.sh --system   # → /usr      (needs sudo)
```

Then:

1. **Restart Plasma** (log out/in, or `killall plasmashell && plasmashell --replace &`)
2. Right-click panel → **Add Widgets…** → **AI Usage** / **Uso de IA**
3. Right-click widget → **Configure…** → paste API keys → **Save API keys**

Keys stay on your machine only:

```text
~/.config/kde-cuotas/plasmoid.conf
```

---

## Dependencies by distro

The C++ side is **pure Qt 6** (no Plasma C++ libraries). You only need a Plasma 6 session to host the plasmoid.

### Arch / CachyOS / Manjaro

```bash
sudo pacman -S --needed base-devel cmake extra-cmake-modules \
  qt6-base qt6-declarative qt6-svg plasma-workspace
```

### Fedora (KDE)

```bash
sudo dnf install -y cmake extra-cmake-modules gcc-c++ \
  qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtsvg-devel \
  plasma-workspace
```

### openSUSE

```bash
sudo zypper install -y cmake extra-cmake-modules gcc-c++ \
  qt6-base-devel qt6-declarative-devel qt6-svg-devel \
  plasma6-workspace
```

### Debian / Kubuntu / KDE neon

```bash
sudo apt-get update
sudo apt-get install -y build-essential cmake extra-cmake-modules \
  qt6-base-dev qt6-declarative-dev libqt6svg6-dev \
  plasma-workspace
```

---

## Manual build

```bash
cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build build -j"$(nproc)"
cmake --install build
```

### Where files go

| Piece | User (`~/.local`) | System (`/usr`) |
|-------|-------------------|-----------------|
| Plasmoid package | `share/plasma/plasmoids/org.kde.cuotas/` | same under `/usr` |
| QML plugin | `lib/qt6/qml/org/kde/cuotas/` (or `lib64/…`) | same under `/usr` |

CMake auto-detects the Qt QML dir (`qtpaths`, `lib` vs `lib64`, `PLANFUEL_QMLDIR` override).

### User install + QML import path

Plasma finds plasmoids under `~/.local/share` automatically.  
Qt **does not** always search `~/.local/lib/qt6/qml`, so user installs also write:

- `~/.config/environment.d/qml-planfuel.conf`
- `~/.config/plasma-workspace/env/qml-planfuel.sh`

Those apply after a new login. For an immediate test:

```bash
export QML_IMPORT_PATH="$HOME/.local/lib/qt6/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
export QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
killall plasmashell; plasmashell --replace &
```

**System install (`--system`) does not need this** — `/usr/lib/qt6/qml` is on the default path.

---

## Providers

| Provider | URL | Authorization |
|----------|-----|-----------------|
| **Z.ai** | `https://api.z.ai/api/monitor/usage/quota/limit` | raw key (**no** `Bearer`) |
| **MiniMax** | `https://api.minimax.io/v1/token_plan/remains` | `Bearer <key>` |

> MiniMax: use `/v1/token_plan/remains`. The older `/coding_plan/remains` path asks for cookies and is not used.

---

## Project layout

```text
planfuel/
├── scripts/install.sh      # one-shot installer (user/system + deps hints)
├── package/metadata.json   # Plasma id: org.kde.cuotas
├── contents/ui/            # QML (main, cards, capsule bar, config)
├── contents/config/        # KConfig schema + config categories
├── resources/              # brand logos
└── src/                    # Qt QML plugin + HTTP providers
```

Plugin id stays `org.kde.cuotas` (Plasma paths); product name is **PlanFuel**.

---

## Uninstall

```bash
# User install
rm -rf ~/.local/share/plasma/plasmoids/org.kde.cuotas
rm -rf ~/.local/lib/qt6/qml/org/kde/cuotas
rm -rf ~/.local/lib64/qt6/qml/org/kde/cuotas   # if present
rm -f  ~/.config/environment.d/qml-planfuel.conf
rm -f  ~/.config/plasma-workspace/env/qml-planfuel.sh
kbuildsycoca6

# System install
sudo rm -rf /usr/share/plasma/plasmoids/org.kde.cuotas
sudo rm -rf /usr/lib/qt6/qml/org/kde/cuotas
sudo rm -rf /usr/lib64/qt6/qml/org/kde/cuotas
```

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| Widget missing from Add Widgets | `kbuildsycoca6`, confirm `metadata.json` has `"KPackageStructure": "Plasma/Applet"` |
| `module "org.kde.cuotas" is not installed` | QML path missing — use system install, or export `QML_IMPORT_PATH` / re-login after user install |
| `Error fetching` / empty bars | Configure API keys; check network; Z.ai needs raw key (no Bearer) |
| Build can't find Qt6 | Install `qt6-*-devel` / `qt6-*-dev` packages for your distro |

Debug the plugin without Plasma:

```bash
export QML_IMPORT_PATH="$HOME/.local/lib/qt6/qml"
qmlscene6 -I "$QML_IMPORT_PATH" - <<<''  # or a small test .qml that imports org.kde.cuotas
```

---

## Is “install on any KDE” hard?

Not really, once split correctly:

1. **Plasmoid package** = metadata + QML + icons → copy into `…/plasma/plasmoids/<id>/` (works everywhere Plasma 6 lives).
2. **C++ QML module** = one `.so` + `qmldir` under Qt’s QML import tree (`…/qt6/qml/org/kde/cuotas/`).
3. **Deps** = only **Qt 6.5+** to *build* the plugin; Plasma is the *host*, not a link-time dependency.

What varies by distro is package names and `lib` vs `lib64` — `scripts/install.sh` + CMake path detection cover that. Shipping binary packages (AUR / COPR / PPA) is optional polish, not required for “works on my machine + friends’ machines”.

---

## License

MIT — see [LICENSE](LICENSE).
