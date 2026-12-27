#!/usr/bin/env bash
# Install the built package with the real install.sh and open the widget in Plasma's
# own applet host, under a virtual X server. CI only: it needs plasma-sdk
# (plasmoidviewer), xvfb, dbus, xdotool, imagemagick, nodejs and curl, and it
# writes to $HOME.
#
#   test-plasma.sh <package.tar.gz> <screenshot dir>
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PACKAGE="$(readlink -f "$1")"
SHOTS="$(readlink -f "$2")"
ID="io.github.mfarro1522.aiusage"

if [[ -z "${AIUSAGE_IN_SESSION:-}" ]]; then
  XDG_RUNTIME_DIR="$(mktemp -d)"; export XDG_RUNTIME_DIR
  export AIUSAGE_IN_SESSION=1
  exec dbus-run-session -- xvfb-run -a -s "-screen 0 900x700x24" "$0" "$PACKAGE" "$SHOTS"
fi

# ── Install from a local release that is newer than nothing ──────────────
version="$(tar -xzOf "$PACKAGE" "./share/plasma/plasmoids/$ID/metadata.json" | sed -n 's/.*"Version": "\([0-9.]*\)".*/\1/p')"
rel="$(mktemp -d)"
mkdir "$rel/v$version"
cp "$PACKAGE" "$rel/v$version/"
(cd "$rel/v$version" && sha256sum -- *.tar.gz > SHA256SUMS)
echo "$version" > "$rel/latest"
node "$HERE/fake-releases.mjs" "$rel" & server=$!
viewer=""
trap 'kill $server $viewer 2>/dev/null || true' EXIT
for _ in {1..50}; do [[ -s "$rel/port" ]] && break; sleep 0.1; done
export AIUSAGE_RELEASES_URL="http://127.0.0.1:$(<"$rel/port")/releases"
# No plasmashell runs here, so there is nothing to restart.
env -u DISPLAY bash < "$ROOT/install.sh"

# The next check for updates must offer something, to see the banner.
echo 99.0.0 > "$rel/latest"

# ── Open it like a panel would ───────────────────────────────────────────
export LANG=C.UTF-8 QT_FORCE_STDERR_LOGGING=1
# shellcheck disable=SC1091
source "$HOME/.config/plasma-workspace/env/qml-aiusage.sh"
log="$SHOTS/plasmoidviewer.log"
plasmoidviewer -a "$ID" -f horizontal -l topedge -s 600x60 > "$log" 2>&1 & viewer=$!
window=""
for _ in {1..60}; do
  window="$(xdotool search --onlyvisible --pid "$viewer" 2>/dev/null | tail -n1 || true)"
  [[ -n "$window" ]] && break
  sleep 0.5
done
sleep 5
import -window root "$SHOTS/1-panel.png"
[[ -n "$window" ]] || { cat "$log"; echo "FAIL: no window"; exit 1; }
xdotool getwindowgeometry "$window"
kill -0 "$viewer"

# plasmoidviewer pads the applet; try the centre of its window.
eval "$(xdotool getwindowgeometry --shell "$window")"
xdotool mousemove $((X + WIDTH / 2)) $((Y + HEIGHT / 2)) click 1
sleep 5
import -window root "$SHOTS/2-popup.png"
kill -0 "$viewer" || { cat "$log"; echo "FAIL: the host crashed"; exit 1; }

echo "── log ──"; cat "$log"
if grep -E "aiusage.*(Error|is not a type|not installed|unavailable|undefined|Cannot|Unable)" "$log"; then
  echo "FAIL: the widget reported QML errors"
  exit 1
fi
echo "The widget loads in Plasma"
