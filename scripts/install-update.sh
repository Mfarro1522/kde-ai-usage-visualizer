#!/usr/bin/env bash
# Update install for the redesigned plasmoid (0.4.0).
# Installs the current tree over any existing copy and restarts Plasma
# so you see the new overview/summary layout immediately.
#
# Usage:
#   ./scripts/install-update.sh              # user install (default, preserves keys)
#   ./scripts/install-update.sh --system     # /usr install (needs sudo)
#   ./scripts/install-update.sh --clean      # purge old ns then install (keys preserved)
#   ./scripts/install-update.sh --purge      # purge settings + cache (!:nuke)
#   ./scripts/install-update.sh --pull       # git pull --ff-only primero, luego instala

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MODE="user"    # user | system
CLEAN=0        # remove old copies first (preserves keys)
PURGE=0
PULL=0         # git pull --ff-only before installing
for arg in "$@"; do
  case "$arg" in
    --system|-s) MODE="system" ;;
    --user|-u)   MODE="user" ;;
    --clean|-c)  CLEAN=1 ;;
    --purge|-p)  PURGE=1; CLEAN=1 ;;
    --pull)      PULL=1 ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

# ────────────────────────────────────────────────────────────────────────
# Fetch + optional pull (spec: docs/superpowers/specs/2026-07-28-install-update-pull-design.md)
# Always checks the upstream of the CURRENT branch and warns when behind.
# With --pull: fast-forward first (clean tree required), then re-exec so the
# newly pulled version of this script is what runs.
# ────────────────────────────────────────────────────────────────────────
if upstream_ref="$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null)" \
   && [[ -n "$upstream_ref" ]]; then
  if timeout 10 git fetch --quiet 2>/dev/null; then
    behind="$(git rev-list --count 'HEAD..@{u}' 2>/dev/null || echo 0)"
    if [[ "$PULL" -eq 1 && "$behind" -gt 0 ]]; then
      if [[ -n "$(git status --porcelain)" ]]; then
        echo "==> --pull requiere el tree limpio. Commitea o stashea estos archivos:" >&2
        git status --short >&2
        exit 1
      fi
      echo "==> git pull --ff-only ($behind commit(s) nuevos de $upstream_ref)"
      git pull --ff-only || { echo "==> git pull falló; resuélvelo a mano y reintenta" >&2; exit 1; }
      if [[ "${AIUSAGE_NO_PULL_REEXEC:-0}" != "1" ]]; then
        echo "==> Re-ejecutando con la versión actualizada del script"
        AIUSAGE_NO_PULL_REEXEC=1 exec "$0" "$@"
      fi
    elif [[ "$PULL" -eq 1 ]]; then
      echo "==> git: ya al día con $upstream_ref"
    elif [[ "$behind" -gt 0 ]]; then
      echo "==> ⚠ Estás $behind commit(s) detrás de $upstream_ref — ejecuta con --pull para instalar la versión actual"
    fi
  else
    echo "==> (no se pudo comprobar $upstream_ref — instalando desde el tree local)"
  fi
else
  echo "==> (rama sin upstream configurado — instalando desde el tree local)"
fi

ID="io.github.mfarro1522.aiusage"
OLD_ID="io.github.Mfarro1522.aiusage"  # legacy caps spelling

# plasmashell restart + QML import-path plumbing lives in the shared library
# (ARQ-04c): install.sh and install-update.sh used to keep separate, already-
# diverging copies of this ~80-line block.
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/plasmashell-restart.sh"

echo "==> Update: $ID version $(grep -E 'project\(.*VERSION' CMakeLists.txt | sed 's/.*VERSION \([0-9.]*\).*/\1/') — mode=$MODE clean=$CLEAN purge=$PURGE"

if [[ "$PURGE" -eq 1 ]]; then
  echo "  !! --purge will DELETE credentials (plasmoid.conf) and cache !!"
  read -rp "Type PURGE to confirm: " ans
  [[ "$ans" == "PURGE" ]] || { echo "Abort."; exit 1; }
  ./scripts/uninstall.sh --${MODE} --purge
elif [[ "$CLEAN" -eq 1 ]]; then
  ./scripts/uninstall.sh --${MODE}
else
  # Even without --clean, remove any stale installs in the OTHER location
  # plus the old namespace spelling, so the user doesn't run two copies.
  echo "==> Removing stale locations (preserving keys)"
  rm -rf "$HOME/.local/share/plasma/plasmoids/$OLD_ID" 2>/dev/null || true
  rm -rf "$HOME/.local/lib/qt6/qml/io/github/mfarro1522/aiusage" 2>/dev/null || true
  rm -rf "$HOME/.local/lib64/qt6/qml/io/github/mfarro1522/aiusage" 2>/dev/null || true
  if command -v kpackagetool6 >/dev/null 2>&1; then
    # kpackagetool6 prints "el complemento X no está instalado." to stdout
    # when the package isn't registered — suppress both streams.
    kpackagetool6 -t Plasma/Applet -r "$OLD_ID" >/dev/null 2>&1 || true
  fi
fi

# One-time migration: pre-0.2 releases stored API keys in the plasmoid kcfg
# (plasma-appletsrc, mode 0644, plaintext). Strip them so a future cfg_ alias
# can't re-expose them, keeping a one-off backup at 0600 just in case.
APPLET_SRC="$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc"
if [[ -f "$APPLET_SRC" ]] && grep -qE '^(zai_api_key|minimax_api_key)=' "$APPLET_SRC"; then
  echo "==> Stripping legacy plaintext API keys from appletsrc (backup kept)"
  [[ -f "$APPLET_SRC.bak-aiusage" ]] || cp "$APPLET_SRC" "$APPLET_SRC.bak-aiusage"
  chmod 600 "$APPLET_SRC.bak-aiusage"
  sed -i -E '/^(zai_api_key|minimax_api_key)=/d' "$APPLET_SRC"
fi

echo "==> Install ($MODE)"
# install-update owns the final restart below. Avoid bouncing the whole Plasma
# shell twice when install.sh is invoked as this script's build/install phase.
AIUSAGE_SKIP_PLASMASHELL_RESTART=1 ./scripts/install.sh --${MODE}

echo "==> Plasma cache reset"
if command -v kbuildsycoca6 >/dev/null 2>&1; then
  kbuildsycoca6 >/dev/null 2>&1 || true
fi

# ────────────────────────────────────────────────────────────────────────
# Restart plasmashell
# ────────────────────────────────────────────────────────────────────────
# User installs need QML_IMPORT_PATH visible to the plasmashell service; the
# drop-in + restart (with the unmanaged-process and no-systemd fallbacks)
# live in the shared library sourced above.
echo "==> Restart plasmashell"

qml_base=""
if [[ "$MODE" == "user" ]]; then
  for d in "${HOME}/.local/lib/qt6/qml" "${HOME}/.local/lib64/qt6/qml"; do
    if [[ -d "$d/io/github/mfarro1522/aiusage" ]]; then
      qml_base="$d"
      break
    fi
  done
fi

restart_plasmashell_with_qml "$qml_base" || true

echo
echo "==> Done"
echo "  Installed:  $(grep '"Version"' package/metadata.json | tail -1)"
echo "  Credentials preserved in ~/.config/aiusage/plasmoid.conf: $(ls -l ~/.config/aiusage/plasmoid.conf 2>/dev/null | awk '{print $1,$3,$9}' || echo not-found)"
echo "  QML plugin: $(ls ~/.local/lib/qt6/qml/io/github/mfarro1522/aiusage/libaiusage_qmlplugin.so ~/.local/lib64/qt6/qml/io/github/mfarro1522/aiusage/libaiusage_qmlplugin.so 2>/dev/null | head -1)"
echo
echo "  Open the widget config to see:"
echo "    • Panel: ring with % inside, icon fallback on vertical panels"
echo "    • Popup: summary (tightest quota) + provider tabs + focused detail"
echo "    • Providers: status rows + Save/Cancel editors"
echo "    • Appearance: main decisions (shape/density) + live preview of the real panel component"
echo
echo "  If the widget still shows the old layout, remove and re-add it"
echo "  from the panel, or: ./scripts/uninstall.sh --all && ./scripts/install-update.sh --user"
echo "  Keys are kept unless you pass --purge."
