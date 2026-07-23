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

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

MODE="user"    # user | system
CLEAN=0        # remove old copies first (preserves keys)
PURGE=0
for arg in "$@"; do
  case "$arg" in
    --system|-s) MODE="system" ;;
    --user|-u)   MODE="user" ;;
    --clean|-c)  CLEAN=1 ;;
    --purge|-p)  PURGE=1; CLEAN=1 ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

ID="io.github.mfarro1522.aiusage"
OLD_ID="io.github.Mfarro1522.aiusage"  # legacy caps spelling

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
    kpackagetool6 -t Plasma/Applet -r "$OLD_ID" 2>/dev/null || true
  fi
fi

echo "==> Install ($MODE)"
./scripts/install.sh --${MODE}

echo "==> Plasma cache reset"
if command -v kbuildsycoca6 >/dev/null 2>&1; then
  kbuildsycoca6 >/dev/null 2>&1 || true
fi

echo "==> Restart plasmashell"

# Prefer the user systemd unit when available. On CachyOS/Plasma 6,
# plasmashell is a Type=dbus user service; starting it manually after
# killall leaves the service inactive and makes its lifetime depend on the
# terminal that launched it.
if command -v systemctl >/dev/null 2>&1 \
    && systemctl --user cat plasma-plasmashell.service >/dev/null 2>&1; then
  echo "  Restarting plasma-plasmashell.service via systemd --user"
  if systemctl --user restart plasma-plasmashell.service; then
    :
  else
    echo "  systemd restart failed; using detached fallback" >&2
    systemctl --user reset-failed plasma-plasmashell.service 2>/dev/null || true
    systemctl --user start plasma-plasmashell.service 2>/dev/null || true
  fi
else
  # Fallback for sessions without the Plasma systemd unit. A bare `&` leaves
  # the process in the terminal's session, so closing the terminal can send
  # it SIGHUP. setsid detaches the session, nohup ignores SIGHUP, and disown
  # removes the shell job association.
  start_detached() {
    if command -v setsid >/dev/null 2>&1; then
      nohup setsid "$@" </dev/null >/dev/null 2>&1 &
    else
      nohup "$@" </dev/null >/dev/null 2>&1 &
    fi
    local pid=$!
    disown "$pid" 2>/dev/null || true
  }

  killall plasmashell 2>/dev/null || true
  sleep 0.3

  # On Wayland prefer the Plasma launcher when available. Plasma 6 commonly
  # installs it as kstart6, while some distributions keep the kstart name.
  if [[ "${XDG_SESSION_TYPE:-}" == "wayland" ]]; then
    if command -v kstart6 >/dev/null 2>&1; then
      start_detached kstart6 plasmashell --replace
    elif command -v kstart >/dev/null 2>&1; then
      start_detached kstart plasmashell --replace
    else
      start_detached plasmashell --replace
    fi
  else
    start_detached plasmashell --replace
  fi
fi

echo
echo "==> Done"
echo "  Installed:  $(cat package/metadata.json | grep Version | tail -1)"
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
