#!/usr/bin/env bash
# Uninstall the AI Usage plasmoid (user + system locations).
# Usage:
#   ./scripts/uninstall.sh           # remove ~/.local install
#   ./scripts/uninstall.sh --system  # remove /usr install (needs sudo)
#   ./scripts/uninstall.sh --all     # remove everything it finds
#
# Credentials in ~/.config/aiusage/plasmoid.conf are PRESERVED unless you
# pass --purge (which removes settings + cache). Use --purge only if you
# really want to nuke keys.
set -euo pipefail

MODE="user"   # user | system | all
PURGE=0
for arg in "$@"; do
  case "$arg" in
    --system|-s) MODE="system" ;;
    --user|-u) MODE="user" ;;
    --all|-a) MODE="all" ;;
    --purge|-p) PURGE=1 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

ID="io.github.mfarro1522.aiusage"

remove_one() {
  local path="$1"
  if [[ -e "$path" ]]; then
    echo "  rm $path"
    rm -rf "$path"
  fi
}

echo "==> Uninstall — mode=$MODE purge=$PURGE — $ID"

if [[ "$MODE" == "user" || "$MODE" == "all" ]]; then
  echo "[user]"
  remove_one "$HOME/.local/share/plasma/plasmoids/$ID"
  remove_one "$HOME/.local/lib/qt6/qml/io/github/mfarro1522/aiusage"
  remove_one "$HOME/.local/lib64/qt6/qml/io/github/mfarro1522/aiusage"
  # kpackagetool6 registration (Plasma 6)
  if command -v kpackagetool6 >/dev/null 2>&1; then
    kpackagetool6 -t Plasma/Applet -r "$ID" 2>/dev/null || true
  fi
fi

if [[ "$MODE" == "system" || "$MODE" == "all" ]]; then
  echo "[system]"
  # caller will supply sudo if needed
  remove_one "/usr/share/plasma/plasmoids/$ID"
  remove_one "/usr/lib/qt6/qml/io/github/mfarro1522/aiusage"
  remove_one "/usr/lib64/qt6/qml/io/github/mfarro1522/aiusage"
  # old namespace pre-0.4
  remove_one "/usr/share/plasma/plasmoids/io.github.Mfarro1522.aiusage"
fi

if [[ "$PURGE" -eq 1 ]]; then
  echo "[purge settings + cache]"
  echo "  !! Removing $HOME/.config/aiusage and cache — credentials will be lost !!"
  read -rp "Type PURGE to confirm: " confirm
  if [[ "$confirm" == "PURGE" ]]; then
    rm -rf "$HOME/.config/aiusage"
    rm -rf "$HOME/.local/share/aiusage"
    # QML session-env helpers: remove the current name (qml-aiusage.*) AND the
    # legacy qml-planfuel.* from pre-rename installs (ARQ-06).
    rm -f "$HOME/.config/environment.d/qml-aiusage.conf" \
          "$HOME/.config/environment.d/qml-planfuel.conf"
    rm -f "$HOME/.config/plasma-workspace/env/qml-aiusage.sh" \
          "$HOME/.config/plasma-workspace/env/qml-planfuel.sh"
    echo "  purged"
  else
    echo "  purge aborted (typed '$confirm')"
  fi
else
  echo "[credentials preserved]"
  echo "  Your keys are safe in ~/.config/aiusage/plasmoid.conf (0600)."
  ls -l "$HOME/.config/aiusage/plasmoid.conf" 2>/dev/null || true
fi

if command -v kbuildsycoca6 >/dev/null 2>&1; then
  kbuildsycoca6 >/dev/null 2>&1 || true
fi

echo
echo "Done. Restart the panel if needed:"
echo "  killall plasmashell && kstart plasmashell --replace &"
