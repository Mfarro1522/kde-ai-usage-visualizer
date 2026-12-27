#!/usr/bin/env bash
# Install the built package with the real install.sh and open the widget in Plasma's
# own applet hosts, under a virtual X server. CI only: it writes to $HOME and needs
# plasma-desktop, plasma-sdk, xvfb, dbus, xdotool, imagemagick, nodejs and curl.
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

# ── Sample data: a Claude session that is 58% used ───────────────────────
mkdir -p "$HOME/.local/bin"
printf '#!/bin/sh\nexit 1\n' > "$HOME/.local/bin/claude"
chmod 755 "$HOME/.local/bin" "$HOME/.local/bin/claude"
node -e '
const reset = h => new Date(Date.now() + h * 3600e3).toISOString()
console.log(JSON.stringify({ cachedUsageUtilization: { fetchedAtMs: Date.now(), utilization: {
    five_hour: { utilization: 58, resets_at: reset(3) },
    seven_day: { utilization: 21, resets_at: reset(90) } } } }))' > "$HOME/.claude.json"

# ── Open it ──────────────────────────────────────────────────────────────
export LANG=C.UTF-8 QT_FORCE_STDERR_LOGGING=1
# shellcheck disable=SC1091
source "$HOME/.config/plasma-workspace/env/qml-aiusage.sh"
fail() { cat "$SHOTS"/*.log; echo "FAIL: $*"; exit 1; }

show() { # name, command...
  local name="$1" log="$SHOTS/$1.log"; shift
  "$@" > "$log" 2>&1 & viewer=$!
  sleep 12
  if [[ "$name" == popup ]]; then
    # plasmawindowed starts at 0,0 (there is no window manager) with the compact
    # representation, which opens the popup on click.
    import -window root "$SHOTS/compact.png"
    xdotool mousemove 80 80 click 1
    sleep 6
  fi
  import -window root "$SHOTS/$name.png"
  kill -0 "$viewer" 2>/dev/null || fail "$name: the host exited"
  kill "$viewer"; wait "$viewer" 2>/dev/null || true
  echo "── $name ──"; cat "$log"
  # QML errors carry the path of the file, which contains the applet id.
  ! grep -E "aiusage.*:[0-9]+|$ID.*(does not exist|invalid)|is not installed" "$log" || fail "$name: errors above"
}

# The compact representation, in a panel. The provider backend creates this file
# the first time it runs, so it proves that the C++ plugin was loaded.
rm -rf "$HOME/.config/aiusage"
show panel plasmoidviewer -a "$ID" -f horizontal -l topedge -s 800x400
[[ -f "$HOME/.config/aiusage/plasmoid.conf" ]] || fail "panel: the plugin did not run"
[[ "$(stat -c %a "$HOME/.config/aiusage/plasmoid.conf")" == 600 ]] || fail "plasmoid.conf is not 0600"

# The popup. PopupContent.qml asks for the latest release
# when it is created, so the request proves that it was.
: > "$rel/log"
show popup plasmawindowed "$ID"
grep -q "HEAD latest" "$rel/log" || fail "popup: the content was not created"
echo "The widget loads in Plasma"
