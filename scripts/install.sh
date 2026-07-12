#!/usr/bin/env bash
# PlanFuel one-shot installer for Plasma 6 (any distro).
# Usage:
#   ./scripts/install.sh              # user install → ~/.local
#   ./scripts/install.sh --system     # system install → /usr (needs sudo)
#   ./scripts/install.sh --deps-only  # print package install commands
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MODE="user"
DEPS_ONLY=0
JOBS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"

for arg in "$@"; do
  case "$arg" in
    --system|-s) MODE="system" ;;
    --user|-u)   MODE="user" ;;
    --deps-only) DEPS_ONLY=1 ;;
    -h|--help)
      sed -n '2,8p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

detect_pm() {
  if command -v pacman >/dev/null 2>&1; then echo pacman
  elif command -v dnf >/dev/null 2>&1; then echo dnf
  elif command -v zypper >/dev/null 2>&1; then echo zypper
  elif command -v apt-get >/dev/null 2>&1; then echo apt
  else echo unknown
  fi
}

print_deps() {
  local pm
  pm="$(detect_pm)"
  echo "Detected package manager: $pm"
  echo
  case "$pm" in
    pacman)
      cat <<'EOF'
# Arch / CachyOS / Manjaro
sudo pacman -S --needed base-devel cmake extra-cmake-modules \
  qt6-base qt6-declarative qt6-svg plasma-workspace
EOF
      ;;
    dnf)
      cat <<'EOF'
# Fedora / KDE spin
sudo dnf install -y cmake extra-cmake-modules gcc-c++ \
  qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtsvg-devel \
  plasma-workspace
EOF
      ;;
    zypper)
      cat <<'EOF'
# openSUSE
sudo zypper install -y cmake extra-cmake-modules gcc-c++ \
  qt6-base-devel qt6-declarative-devel qt6-svg-devel \
  plasma6-workspace
EOF
      ;;
    apt)
      cat <<'EOF'
# Debian / Kubuntu / KDE neon
sudo apt-get update
sudo apt-get install -y build-essential cmake extra-cmake-modules \
  qt6-base-dev qt6-declarative-dev libqt6svg6-dev \
  plasma-workspace
EOF
      ;;
    *)
      cat <<'EOF'
# Unknown distro — install manually:
#   - CMake ≥ 3.21, C++20 compiler
#   - Qt 6.5+: Core, Gui, Network, Qml, Quick, Svg
#   - KDE Plasma 6 (for the panel / plasmoid host)
EOF
      ;;
  esac
}

if [[ "$DEPS_ONLY" -eq 1 ]]; then
  print_deps
  exit 0
fi

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "Missing dependency: $1" >&2
    echo "Run: $0 --deps-only" >&2
    exit 1
  fi
}

need cmake
if ! command -v g++ >/dev/null 2>&1 && ! command -v clang++ >/dev/null 2>&1; then
    echo "Missing dependency: C++ compiler (g++ or clang++)" >&2
    echo "Run: $0 --deps-only" >&2
    exit 1
fi

if [[ "$MODE" == "user" ]]; then
  PREFIX="${HOME}/.local"
  echo "==> User install → ${PREFIX}"
else
  PREFIX="/usr"
  echo "==> System install → ${PREFIX} (sudo required at install step)"
fi

echo "==> Configure"
cmake -B build \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="${PREFIX}"

echo "==> Build (-j${JOBS})"
cmake --build build -j"${JOBS}"

echo "==> Install"
if [[ "$MODE" == "system" ]]; then
  sudo cmake --install build
else
  cmake --install build
  # Plasma finds plasmoids under ~/.local/share automatically.
  # QML modules under ~/.local/lib need an import path for the session.
  mkdir -p "${HOME}/.config/environment.d" "${HOME}/.config/plasma-workspace/env"
  cat > "${HOME}/.config/environment.d/qml-planfuel.conf" <<EOF
QML_IMPORT_PATH=\${HOME}/.local/lib/qt6/qml:\${HOME}/.local/lib64/qt6/qml
QML2_IMPORT_PATH=\${HOME}/.local/lib/qt6/qml:\${HOME}/.local/lib64/qt6/qml
EOF
  chmod 600 "${HOME}/.config/environment.d/qml-planfuel.conf"
  cat > "${HOME}/.config/plasma-workspace/env/qml-planfuel.sh" <<'EOF'
#!/bin/sh
for d in "${HOME}/.local/lib/qt6/qml" "${HOME}/.local/lib64/qt6/qml"; do
  if [ -d "$d" ]; then
    export QML_IMPORT_PATH="${d}${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
    export QML2_IMPORT_PATH="${d}${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
  fi
done
EOF
  chmod 700 "${HOME}/.config/plasma-workspace/env/qml-planfuel.sh"
  echo "==> Wrote QML import path helpers for user session"
fi

if command -v kbuildsycoca6 >/dev/null 2>&1; then
  kbuildsycoca6 >/dev/null 2>&1 || true
fi

echo
echo "Done."
echo "  1. Log out/in (or: killall plasmashell && plasmashell --replace &)"
echo "  2. Panel → Add Widgets → search «AI Usage» / «Uso de IA»"
echo "  3. Configure → paste Z.ai + MiniMax keys → Save"
echo
if [[ "$MODE" == "user" ]]; then
  echo "Note: user installs need QML_IMPORT_PATH (configured above)."
  echo "      Prefer --system if you want zero session env tweaks."
fi
