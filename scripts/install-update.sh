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
# User installs need QML_IMPORT_PATH visible to the plasmashell service.
# The plasma-plasmashell.service unit does NOT inherit env from startplasma-*,
# so we drop a small override file BEFORE the restart — otherwise the widget
# shows "module … is not installed" even after a successful build.
echo "==> Restart plasmashell"

needs_qml_dropin=0
qml_base=""
if [[ "$MODE" == "user" ]]; then
  for d in "${HOME}/.local/lib/qt6/qml" "${HOME}/.local/lib64/qt6/qml"; do
    if [[ -d "$d/io/github/mfarro1522/aiusage" ]]; then
      qml_base="$d"
      needs_qml_dropin=1
      break
    fi
  done
fi

if [[ "$needs_qml_dropin" -eq 1 ]]; then
  dropin_dir="${HOME}/.config/systemd/user/plasma-plasmashell.service.d"
  dropin_file="${dropin_dir}/qml-import-path.conf"
  mkdir -p "$dropin_dir"
  cat > "$dropin_file" <<EOF
[Service]
Environment="QML_IMPORT_PATH=${qml_base}"
Environment="QML2_IMPORT_PATH=${qml_base}"
EOF
  echo "  Wrote systemd user drop-in: $dropin_file"
fi

if command -v systemctl >/dev/null 2>&1 \
   && systemctl --user cat plasma-plasmashell.service >/dev/null 2>&1; then
  echo "  Restarting plasma-plasmashell.service via systemd --user"
  systemctl --user daemon-reload 2>/dev/null || true

  # A running shell may belong to startplasma/session scope while this dbus
  # unit is inactive. In that case `systemctl restart` returns success but
  # cannot replace the process that still owns org.kde.plasmashell, so it
  # keeps the old QML plugin loaded. Stop that real process first.
  if ! systemctl --user is-active --quiet plasma-plasmashell.service \
     && pgrep -x plasmashell >/dev/null 2>&1; then
    old_pid="$(pgrep -xo plasmashell 2>/dev/null || true)"
    echo "  Replacing unmanaged plasmashell process${old_pid:+ (PID ${old_pid})}"
    if command -v kquitapp6 >/dev/null 2>&1; then
      kquitapp6 plasmashell >/dev/null 2>&1 || true
    else
      killall plasmashell 2>/dev/null || true
    fi
    for _ in {1..50}; do
      pgrep -x plasmashell >/dev/null 2>&1 || break
      sleep 0.1
    done
    if pgrep -x plasmashell >/dev/null 2>&1; then
      killall plasmashell 2>/dev/null || true
      sleep 0.3
    fi
  fi

  if systemctl --user restart plasma-plasmashell.service; then
    new_pid="$(systemctl --user show plasma-plasmashell.service \
               --property=MainPID --value 2>/dev/null || true)"
    if [[ -z "$new_pid" || "$new_pid" == "0" ]] || ! kill -0 "$new_pid" 2>/dev/null; then
      echo "  systemd reported success but plasmashell has no live MainPID" >&2
      exit 1
    fi
    echo "  plasmashell restarted successfully (PID ${new_pid})"
  else
    echo "  systemd restart failed; trying reset-failed + start" >&2
    systemctl --user reset-failed plasma-plasmashell.service 2>/dev/null || true
    systemctl --user start plasma-plasmashell.service 2>/dev/null || true
  fi
else
  # No systemd unit — detached fallback so the terminal closing doesn't SIGHUP it.
  start_detached() {
    if command -v setsid >/dev/null 2>&1; then
      nohup setsid "$@" </dev/null >/dev/null 2>&1 &
    else
      nohup "$@" </dev/null >/dev/null 2>&1 &
    fi
    disown $! 2>/dev/null || true
  }
  killall plasmashell 2>/dev/null || true
  sleep 0.3
  start_detached plasmashell --replace
fi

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
