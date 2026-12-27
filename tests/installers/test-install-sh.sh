#!/usr/bin/env bash
# End-to-end test of install.sh with a throwaway $HOME, a local release server and
# stubs for the desktop commands. Runs on Linux and in Git Bash on Windows.
# Needs bash, curl, tar and node.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
ID="io.github.mfarro1522.aiusage"
WORK="$(mktemp -d)"
SERVER_PID=""
trap '[[ -n "$SERVER_PID" ]] && kill "$SERVER_PID" 2>/dev/null; rm -rf "$WORK"' EXIT

fail()  { echo "FAIL: $*" >&2; [[ -f "$WORK/out" ]] && cat "$WORK/out" >&2; exit 1; }
check() { local what="$1"; shift; "$@" || fail "$what"; echo "ok - $what"; }
no()    { ! "$@"; }

# ── Stubs ────────────────────────────────────────────────────────────────
BIN="$WORK/bin"; mkdir -p "$BIN"
stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$BIN/$1"; chmod +x "$BIN/$1"; }
stub uname 'case "$1" in -s) echo Linux;; -m) echo x86_64;; esac'
stub plasmashell '[[ -n "${STUB_PLASMA=6.3.4}" ]] || exit 1; echo "plasmashell $STUB_PLASMA"'
stub systemctl 'echo "$*" >> "$STUB_LOG"'
stub kbuildsycoca6 ':'
stub ldd '[[ -z "${STUB_BAD_QT:-}" ]] || echo "version Qt_6.99 not found"'
stub git 'echo "git $*" >> "$STUB_LOG"; d="${@: -1}"; mkdir -p "$d/scripts"
printf "#!/usr/bin/env bash\necho source-build \$* >> \"\$STUB_LOG\"\n" > "$d/scripts/install.sh"; chmod +x "$d/scripts/install.sh"'

# ── Releases ─────────────────────────────────────────────────────────────
REL="$WORK/releases"
ASSET="kde-ai-usage-visualizer-linux-x86_64.tar.gz"
release() { # version
  local pkg="$WORK/pkg-$1"
  mkdir -p "$pkg/lib/qt6/qml/io/github/mfarro1522/aiusage" "$REL/v$1" \
           "$pkg/share/plasma/plasmoids/$ID/contents" "$pkg/share/icons/hicolor" "$pkg/scripts/lib"
  echo "plugin $1" > "$pkg/lib/qt6/qml/io/github/mfarro1522/aiusage/libaiusage_qmlplugin.so"
  printf '{\n    "KPlugin": {\n        "Version": "%s"\n    }\n}\n' "$1" > "$pkg/share/plasma/plasmoids/$ID/metadata.json"
  touch "$pkg/share/plasma/plasmoids/$ID/contents/only-in-$1" "$pkg/share/icons/hicolor/icon-$1"
  cp "$ROOT/scripts/lib/plasmashell-restart.sh" "$pkg/scripts/lib/"
  { cat "$ROOT/install.sh"; echo "# from $1"; } > "$pkg/install.sh"
  tar -czf "$REL/v$1/$ASSET" -C "$pkg" .
  (cd "$REL/v$1" && sha256sum "$ASSET" | sed 's/ \*/  /' > SHA256SUMS)
}
release 1.0.0; release 1.1.0; release 1.10.0; release 2.0.0
echo tampered >> "$REL/v2.0.0/$ASSET"
echo 1.0.0 > "$REL/latest"

NATIVE_REL="$REL"
command -v cygpath >/dev/null 2>&1 && NATIVE_REL="$(cygpath -m "$REL")"
node "$HERE/fake-releases.mjs" "$NATIVE_REL" & SERVER_PID=$!
for _ in {1..50}; do [[ -s "$REL/port" ]] && break; sleep 0.1; done

# ── Environment under test ───────────────────────────────────────────────
export HOME="$WORK/home" STUB_LOG="$WORK/stub.log" PATH="$BIN:$PATH"
export AIUSAGE_RELEASES_URL="http://127.0.0.1:$(<"$REL/port")/releases"
unset DISPLAY WAYLAND_DISPLAY
mkdir -p "$HOME/.config/aiusage"; echo secret > "$HOME/.config/aiusage/plasmoid.conf"
touch "$STUB_LOG"

PLASMOID="$HOME/.local/share/plasma/plasmoids/$ID"
PLUGIN="$HOME/.local/lib/qt6/qml/io/github/mfarro1522/aiusage/libaiusage_qmlplugin.so"
UPDATER="$HOME/.local/share/aiusage/updater"
DROPIN="$HOME/.config/systemd/user/plasma-plasmashell.service.d/qml-import-path.conf"
version_is() { grep -q "\"$1\"" "$PLASMOID/metadata.json" && grep -q "plugin $1\$" "$PLUGIN"; }
run()   { bash "$UPDATER/install.sh" "$@" > "$WORK/out" 2>&1; }
piped() { bash -s -- "$@" < "$ROOT/install.sh" > "$WORK/out" 2>&1; }
downloads() { grep -c "GET download/v$1/$ASSET" "$REL/log" || true; }

# ── Tests ────────────────────────────────────────────────────────────────
head -c "$(($(wc -c < "$ROOT/install.sh") * 9 / 10))" "$ROOT/install.sh" | bash > /dev/null 2>&1 || true
check "a truncated download changes nothing" no test -e "$HOME/.local"

export STUB_PLASMA=5.27.11
check "Plasma 5 is refused" no piped
check "...without installing anything" no test -e "$HOME/.local"
unset STUB_PLASMA
check "installs when piped into bash" piped
check "plasmoid and plugin are in place" version_is 1.0.0
check "session environment is written" test -f "$HOME/.config/environment.d/qml-aiusage.conf"
check "plasmashell drop-in is written" grep -q "$HOME/.local/lib/qt6/qml" "$DROPIN"
check "the updater is left for the Update button" test -x "$UPDATER/install.sh"

check "update with no news succeeds" run --update
check "...without downloading anything" test "$(downloads 1.0.0)" = 1

echo 1.10.0 > "$REL/latest" # 1.10 > 1.9 > 1.1: versions, not strings
check "update installs the new release" run --update
check "...completely" version_is 1.10.0
check "...removing files of the old version" no test -e "$PLASMOID/contents/only-in-1.0.0"
check "...including the updater itself" grep -q "from 1.10.0" "$UPDATER/install.sh"

export STUB_PLASMA=""
check "installs without a display to ask Plasma its version" piped --version 1.10.0
unset STUB_PLASMA

echo 1.1.0 > "$REL/latest"
check "an older latest release is ignored" run --update
check "...keeping the newer one" version_is 1.10.0

echo 2.0.0 > "$REL/latest"
check "a corrupt update is rejected" no run --update
check "a corrupt install is rejected" no piped
check "...without building from source instead" no grep -q source-build "$STUB_LOG"
check "...and keeps the working version" version_is 1.10.0

check "a specific version can be installed" piped --version 1.1.0
check "...it is the requested one" version_is 1.1.0

echo 1.10.0 > "$REL/latest"
export STUB_BAD_QT=1
check "an update for another Qt is refused" no run --update
check "...keeping the working version" version_is 1.1.0
check "an install for another Qt builds from source" piped
check "...with the matching tag" grep -q "git clone.*--branch v1.10.0" "$STUB_LOG"
check "...through scripts/install.sh" grep -q "source-build --user" "$STUB_LOG"
check "...which disables the Update button" no test -e "$UPDATER"
unset STUB_BAD_QT

rm "$REL/latest"
check "a repository without releases is an error" no piped
check "...that says so" grep -q "no published release" "$WORK/out"

check "uninstall works" piped --uninstall
check "...removing the widget" no test -e "$PLASMOID"
check "...and keeping the keys" grep -q secret "$HOME/.config/aiusage/plasmoid.conf"
echo "All installer tests passed"
