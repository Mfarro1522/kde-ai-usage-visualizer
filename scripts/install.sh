#!/usr/bin/env bash
# PlanFuel installer for Plasma 6 (any distro).
#
# Usage:
#   ./scripts/install.sh              # user install → ~/.local
#   ./scripts/install.sh --system     # system install → /usr (needs sudo)
#   ./scripts/install.sh --deps-only  # print package install commands
#   ./scripts/install.sh --check      # verify deps + previous install + session env
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PLASMOID_ID="io.github.mfarro1522.aiusage"

MODE="user"
DEPS_ONLY=0
CHECK_ONLY=0
JOBS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"

for arg in "$@"; do
  case "$arg" in
    --system|-s)  MODE="system" ;;
    --user|-u)    MODE="user" ;;
    --deps-only)  DEPS_ONLY=1 ;;
    --check)      CHECK_ONLY=1 ;;
    -h|--help)
      sed -n '2,9p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

# ────────────────────────────────────────────────────────────────────────
# Distro / package manager detection
# ────────────────────────────────────────────────────────────────────────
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
sudo pacman -S --needed --noconfirm \
  base-devel cmake extra-cmake-modules \
  qt6-base qt6-declarative qt6-svg \
  plasma-workspace
EOF
      ;;
    dnf)
      cat <<'EOF'
# Fedora / KDE spin
sudo dnf install -y \
  cmake extra-cmake-modules gcc-c++ \
  qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtsvg-devel \
  plasma-workspace
EOF
      ;;
    zypper)
      cat <<'EOF'
# openSUSE
sudo zypper install -y \
  cmake extra-cmake-modules gcc-c++ \
  qt6-base-devel qt6-declarative-devel qt6-svg-devel \
  plasma6-workspace
EOF
      ;;
    apt)
      cat <<'EOF'
# Debian / Kubuntu / KDE neon
sudo apt-get update
sudo apt-get install -y \
  build-essential cmake extra-cmake-modules \
  qt6-base-dev qt6-declarative-dev libqt6svg6-dev \
  plasma-workspace
EOF
      ;;
    *)
      cat <<'EOF'
# Unknown distro — install manually:
#   - CMake ≥ 3.21, C++20 compiler (g++ or clang++)
#   - Qt 6.5+: Core, Gui, Network, Qml, Quick, Svg
#   - extra-cmake-modules (ECM)
#   - KDE Plasma 6 (plasma-workspace)
EOF
      ;;
  esac
}

# Check all build + runtime deps. Reports ALL missing at once, then prints the
# distro-specific install command and exits 1. Detection is best-effort: the
# CMake configure step is the final judge for ECM/Qt6 paths.
check_deps() {
  local reasons=()

  if ! command -v cmake >/dev/null 2>&1; then
    reasons+=("cmake: not in PATH")
  fi

  if ! command -v g++ >/dev/null 2>&1 && ! command -v clang++ >/dev/null 2>&1; then
    reasons+=("C++ compiler: neither g++ nor clang++ found")
  fi

  # Qt6 — at least one of these must be present so CMake's find_package(Qt6)
  # succeeds.
  if ! command -v qmake6 >/dev/null 2>&1 \
     && ! command -v qmake-qt6 >/dev/null 2>&1 \
     && ! command -v qtpaths6 >/dev/null 2>&1; then
    reasons+=("Qt6: no qmake6 / qmake-qt6 / qtpaths6 — install qt6-base (or distro equivalent)")
  fi

  # ECM is required for KDEInstallDirs.
  if ! find /usr/lib/cmake /usr/share/cmake /usr/share/ECM \
       -maxdepth 3 -name 'ECMConfig.cmake' 2>/dev/null | grep -q .; then
    reasons+=("extra-cmake-modules: ECMConfig.cmake not found under /usr/{lib,share}/cmake")
  fi

  # plasma-workspace runtime — kpackagetool6 registers the applet, and the
  # plasmoid host has to be installed for the widget to actually run.
  if ! command -v kpackagetool6 >/dev/null 2>&1; then
    reasons+=("plasma-workspace: kpackagetool6 not found — install the plasma-workspace package")
  fi

  if [[ ${#reasons[@]} -eq 0 ]]; then
    return 0
  fi

  echo "==> Missing dependencies:" >&2
  for r in "${reasons[@]}"; do
    echo "    - $r" >&2
  done
  echo >&2
  echo "==> Install them with:" >&2
  print_deps >&2
  exit 1
}

if [[ "$DEPS_ONLY" -eq 1 ]]; then
  print_deps
  exit 0
fi

# ────────────────────────────────────────────────────────────────────────
# Session / install state helpers
# ────────────────────────────────────────────────────────────────────────
user_qml_path() {
  # Echoes the first existing QML import path under ~/.local, or empty.
  for d in "${HOME}/.local/lib/qt6/qml" "${HOME}/.local/lib64/qt6/qml"; do
    [[ -d "$d" ]] && { echo "$d"; return 0; }
  done
}

is_graphical_session() {
  [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]
}

# Make the QML import path visible to plasmashell for user installs. The
# plasma-plasmashell.service unit does NOT inherit environment from
# startplasma-*, so we drop a small systemd override and bounce the service.
# On non-systemd or non-graphical sessions we just print what the user needs
# to do manually.
restart_plasmashell_with_qml() {
  local qml_base="${1:-}"

  if [[ -z "$qml_base" ]]; then
    echo "==> (no user QML path under ~/.local — nothing to restart)"
    return 0
  fi

  if ! is_graphical_session; then
    echo "==> (no graphical session detected — restart Plasma after you log in)"
    return 0
  fi

  if ! command -v systemctl >/dev/null 2>&1; then
    echo "==> (no systemctl — restart Plasma manually after this script ends)"
    return 0
  fi

  local dropin_dir="${HOME}/.config/systemd/user/plasma-plasmashell.service.d"
  local dropin_file="${dropin_dir}/qml-import-path.conf"

  mkdir -p "$dropin_dir"
  cat > "$dropin_file" <<EOF
[Service]
Environment="QML_IMPORT_PATH=${qml_base}"
Environment="QML2_IMPORT_PATH=${qml_base}"
EOF
  echo "==> Wrote systemd user drop-in: $dropin_file"

  if ! systemctl --user cat plasma-plasmashell.service >/dev/null 2>&1; then
    echo "==> (plasma-plasmashell.service not present — restart Plasma manually)"
    return 0
  fi

  echo "==> Restarting plasma-plasmashell.service"
  systemctl --user daemon-reload 2>/dev/null || true

  # Some Plasma sessions start plasmashell directly from startplasma instead
  # of making it the MainPID of plasma-plasmashell.service. Restarting an
  # inactive Type=dbus unit then exits successfully without replacing that
  # already-running process, leaving old QML and C++ plugins in memory.
  if ! systemctl --user is-active --quiet plasma-plasmashell.service \
     && pgrep -x plasmashell >/dev/null 2>&1; then
    local old_pid
    old_pid="$(pgrep -xo plasmashell 2>/dev/null || true)"
    echo "==> Replacing unmanaged plasmashell process${old_pid:+ (PID ${old_pid})}"
    if command -v kquitapp6 >/dev/null 2>&1; then
      kquitapp6 plasmashell >/dev/null 2>&1 || true
    else
      killall plasmashell 2>/dev/null || true
    fi
    for _ in {1..50}; do
      pgrep -x plasmashell >/dev/null 2>&1 || break
      sleep 0.1
    done
    # A hung shell must not keep ownership of org.kde.plasmashell; the user
    # explicitly requested a restart by running the installer.
    if pgrep -x plasmashell >/dev/null 2>&1; then
      killall plasmashell 2>/dev/null || true
      sleep 0.3
    fi
  fi

  if ! systemctl --user restart plasma-plasmashell.service; then
    echo "==> systemd restart failed — try logging out and back in" >&2
    systemctl --user reset-failed plasma-plasmashell.service 2>/dev/null || true
    return 1
  fi

  local new_pid
  new_pid="$(systemctl --user show plasma-plasmashell.service \
             --property=MainPID --value 2>/dev/null || true)"
  if [[ -z "$new_pid" || "$new_pid" == "0" ]] || ! kill -0 "$new_pid" 2>/dev/null; then
    echo "==> plasmashell service reported success but has no live MainPID" >&2
    return 1
  fi
  echo "==> plasmashell restarted successfully (PID ${new_pid})"
  return 0
}

# ────────────────────────────────────────────────────────────────────────
# --check: report state without doing anything
# ────────────────────────────────────────────────────────────────────────
if [[ "$CHECK_ONLY" -eq 1 ]]; then
  echo "==> Dependencies"
  if check_deps 2>&1; then
    echo "    all good"
  fi
  echo
  echo "==> Previous install"
  local_hit=0
  for d in "${HOME}/.local/share/plasma/plasmoids/${PLASMOID_ID}" \
           "/usr/share/plasma/plasmoids/${PLASMOID_ID}"; do
    if [[ -d "$d" ]]; then
      echo "    found: $d"
      local_hit=1
    fi
  done
  [[ "$local_hit" -eq 0 ]] && echo "    none"

  echo
  echo "==> QML module"
  qb="$(user_qml_path)"
  if [[ -n "$qb" && -d "${qb}/io/github/mfarro1522/aiusage" ]]; then
    echo "    ${qb}/io/github/mfarro1522/aiusage"
  else
    echo "    not installed under ~/.local"
  fi

  echo
  echo "==> Session env (what plasmashell currently sees)"
  if is_graphical_session; then
    for p in /proc/[0-9]*/comm; do
      [[ -r "$p" ]] || continue
      [[ "$(cat "$p" 2>/dev/null)" == "plasmashell" ]] || continue
      pid="${p#/proc/}"; pid="${pid%/comm}"
      qip="$(cat /proc/$pid/environ 2>/dev/null | tr '\0' '\n' | grep '^QML_IMPORT_PATH=' || true)"
      if [[ -n "$qip" ]]; then
        echo "    plasmashell (pid $pid): $qip"
      else
        echo "    plasmashell (pid $pid): QML_IMPORT_PATH is NOT set (user install won't load)" >&2
      fi
      break
    done
  else
    echo "    no graphical session detected"
  fi
  exit 0
fi

# ────────────────────────────────────────────────────────────────────────
# Build / install
# ────────────────────────────────────────────────────────────────────────
check_deps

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
  # Plasma finds plasmoids under ~/.local/share automatically. The QML module
  # under ~/.local/lib/qt6/qml needs an import path for the session — both
  # ~/.config/environment.d/ (sourced by plasma-session) and
  # ~/.config/plasma-workspace/env/ (sourced by startplasma-*) are written so
  # either entry point works. The systemd drop-in for plasmashell.service
  # is created separately, below, when we restart it.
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

# Rebuild the sycoca cache so the plasmoid appears in "Add Widgets".
if command -v kbuildsycoca6 >/dev/null 2>&1; then
  kbuildsycoca6 >/dev/null 2>&1 || true
fi

echo "==> Verify"
err=0
if [[ ! -f "${PREFIX}/share/plasma/plasmoids/${PLASMOID_ID}/metadata.json" ]]; then
  echo "    ✗ metadata.json not found at ${PREFIX}/share/plasma/plasmoids/${PLASMOID_ID}/" >&2
  err=1
else
  echo "    ✓ metadata.json"
fi
if [[ "$MODE" == "user" ]]; then
  qm="$(user_qml_path)"
  if [[ -z "$qm" || ! -d "${qm}/io/github/mfarro1522/aiusage" ]]; then
    echo "    ✗ QML module not found under ~/.local" >&2
    err=1
  else
    echo "    ✓ QML module at ${qm}/io/github/mfarro1522/aiusage"
  fi
fi
if [[ "$err" -ne 0 ]]; then
  echo
  echo "Install completed with errors. See messages above." >&2
  exit 1
fi

# Restart plasmashell with the QML import path so the widget loads now.
if [[ "$MODE" == "user" && "${AIUSAGE_SKIP_PLASMASHELL_RESTART:-0}" != "1" ]]; then
  echo
  restart_plasmashell_with_qml "$(user_qml_path)"
fi

echo
echo "Done."
echo "  1. Right-click the panel → Add Widgets → search «AI Usage» / «Uso de IA»"
echo "  2. Right-click the widget → Configure → paste Z.ai + MiniMax keys → Save"
echo
if [[ "$MODE" == "user" ]]; then
  echo "Note: user installs need QML_IMPORT_PATH at session start. The restart above"
  echo "      handles the current session; future logins pick it up automatically"
  echo "      via ~/.config/plasma-workspace/env/qml-planfuel.sh."
  echo "      Prefer --system if you want zero session env tweaks."
fi
