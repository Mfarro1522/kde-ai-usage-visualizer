# PlanFuel

**KDE Plasma 6 plasmoid** that shows how much of your AI coding plans you still have left — at a glance, right on the panel.

Supports:

| Provider | Endpoint | Auth |
|----------|----------|------|
| **Z.ai** (GLM Coding Plan) | `GET /api/monitor/usage/quota/limit` | raw API key (no `Bearer`) |
| **MiniMax** (Coding Plan) | `GET /v1/token_plan/remains` | `Bearer <key>` |

Compact panel view: brand icon + capsule bar + % left.  
Click to expand cards for 5h / weekly windows, reset countdown, and provider switch.

---

## Requirements

- KDE Plasma **6**
- Qt **6.5+**
- CMake **3.21+**
- Packages (Arch / CachyOS names):

```bash
sudo pacman -S --needed base-devel cmake extra-cmake-modules \
  qt6-base qt6-declarative qt6-svg \
  plasma-framework kf6-ki18n kf6-kcoreaddons kf6-kconfig
```

On Fedora/Ubuntu package names differ (`kf6-plasma`, `libplasma-dev`, etc.).

---

## Build & install

### User install (no root) — recommended for trying it out

```bash
git clone https://github.com/Mfarro1522/planfuel.git
cd planfuel
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j"$(nproc)"
cmake --install build --prefix ~/.local
```

Tell Plasma where the QML module lives (once per user):

```bash
mkdir -p ~/.config/environment.d ~/.config/plasma-workspace/env

cat > ~/.config/environment.d/qml-planfuel.conf <<'EOF'
QML_IMPORT_PATH=${HOME}/.local/lib/qt6/qml
QML2_IMPORT_PATH=${HOME}/.local/lib/qt6/qml
EOF

cat > ~/.config/plasma-workspace/env/qml-planfuel.sh <<'EOF'
#!/bin/sh
export QML_IMPORT_PATH="${HOME}/.local/lib/qt6/qml${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
export QML2_IMPORT_PATH="${HOME}/.local/lib/qt6/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
EOF
chmod +x ~/.config/plasma-workspace/env/qml-planfuel.sh

kbuildsycoca6
```

Reload the shell (log out/in, or):

```bash
killall plasmashell
export QML_IMPORT_PATH="$HOME/.local/lib/qt6/qml"
export QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml"
plasmashell --replace &
```

### System install

```bash
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j"$(nproc)"
sudo cmake --install build --prefix /usr
kbuildsycoca6
# restart plasmashell or log out/in
```

---

## Add to the panel

1. Right-click the panel → **Add Widgets…**
2. Search **AI Usage** / **Uso de IA**
3. Drag it onto the panel
4. Right-click the widget → **Configure…** → paste Z.ai + MiniMax keys → **Save API keys**

Keys are stored only on your machine:

```
~/.config/kde-cuotas/plasmoid.conf
```

---

## Project layout

```
planfuel/
├── CMakeLists.txt          # root build (Plasma + Qt6)
├── package/metadata.json   # Plasma 6 package id: org.kde.cuotas
├── contents/
│   ├── config/             # KConfig + config UI entry
│   └── ui/                 # main.qml, ProviderCard, CapsuleBar, Config
├── resources/              # brand logos (Z.ai / MiniMax)
└── src/                    # C++ providers + QML plugin
    ├── provider.*          # base + UsageLimit gadget
    ├── httpprovider.*      # shared HTTP fetch
    ├── zaiprovider.*
    ├── minimaxprovider.*
    ├── providerregistry.*  # singleton for QML
    └── plugin.cpp          # org.kde.cuotas module
```

---

## Notes

- MiniMax coding-plan remotes: use `/v1/token_plan/remains` (not `/coding_plan/remains`, which requires cookies).
- Z.ai expects the **raw** key in `Authorization` (no `Bearer ` prefix).
- Plugin id remains `org.kde.cuotas` for Plasma paths; the product name is **PlanFuel**.

## License

MIT — see [LICENSE](LICENSE).
