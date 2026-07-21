#!/usr/bin/env bash
# Build a KDE Store / Discover-compatible tarball for the plasmoid.
#
# Output: dist/io.github.mfarro1522.aiusage-<version>.tar.gz
#
# The tarball contains the package payload (metadata.json + contents/ +
# resources/) at the root, ready to be uploaded to the KDE Store
# ("Plasma 6 Plasmoid" category) or installed locally via:
#
#   kpackagetool6 -t Plasma/Applet -i <tarball>
#
# This is the GHNS payload only — the C++ plugin (libaiusage_qmlplugin.so)
# and the hicolor icon are NOT bundled. Those must be installed system-wide
# via `./scripts/install.sh` first. The KDE Store listing should document
# this dependency until a self-contained bundle is supported.
#
# Usage:
#   ./scripts/package-plasmoid.sh              # uses version from CMakeLists
#   ./scripts/package-plasmoid.sh --install    # also kpackagetool6 -i it
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DO_INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --install|-i) DO_INSTALL=1 ;;
    -h|--help)
      sed -n '2,18p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
  esac
done

# Pull the version straight out of the top-level CMakeLists.txt so we never
# ship a tarball whose filename disagrees with the embedded version.
VERSION="$(awk '/^project\(kde-ai-usage-visualizer VERSION/ {
  gsub(/[()]/, " "); for (i=1;i<=NF;i++) if ($i=="VERSION") print $(i+1)
}' CMakeLists.txt | head -1)"
if [[ -z "$VERSION" ]]; then
  echo "Could not extract version from CMakeLists.txt" >&2
  exit 1
fi

PLASMOID_ID="io.github.mfarro1522.aiusage"
DIST="$ROOT/dist"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

PKG_DIR="$STAGE/$PLASMOID_ID"
mkdir -p "$PKG_DIR"

echo "==> Staging plasmoid payload (version $VERSION)"
cp package/metadata.json "$PKG_DIR/"
cp -r contents           "$PKG_DIR/"
cp -r resources          "$PKG_DIR/"
# The hicolor icon tree under resources/icons is for system install, not
# the GHNS payload — kpackagetool6 doesn't install icons into the theme.
rm -rf "$PKG_DIR/resources/icons"

# Drop QML bytecode caches and editor backups if present.
find "$PKG_DIR" \( -name '*.qmlc' -o -name '*.jsc' -o -name '*~' \
                -o -name '*.swp' -o -name '.DS_Store' \) -delete

echo "==> Validating payload with kpackagetool6"
if command -v kpackagetool6 >/dev/null 2>&1; then
  kpackagetool6 -t Plasma/Applet --appstream-metainfo "$PKG_DIR" >/dev/null 2>&1 \
    || kpackagetool6 -t Plasma/Applet -l "$PKG_DIR" >/dev/null
  echo "    payload structure OK"
else
  echo "    kpackagetool6 not found — skipping validation (install plasma-workspace)" >&2
fi

mkdir -p "$DIST"
TARBALL="$DIST/${PLASMOID_ID}-${VERSION}.tar.gz"
# kpackagetool6 expects a tarball containing a top-level directory named
# after the package Id, with metadata.json + contents/ + resources/ inside.
# This layout also matches what the KDE Store "Add new" form expects.
tar -czf "$TARBALL" -C "$STAGE" "$PLASMOID_ID"

echo "==> Wrote $TARBALL"
sha256sum "$TARBALL" | sed 's|  .*|  (sha256)|'

# Also drop the metainfo next to it for the KDE Store submission form,
# which sometimes asks for the AppStream metainfo separately.
cp package/io.github.mfarro1522.aiusage.metainfo.xml \
   "$DIST/${PLASMOID_ID}-${VERSION}.metainfo.xml"
echo "==> Wrote $DIST/${PLASMOID_ID}-${VERSION}.metainfo.xml"

if [[ "$DO_INSTALL" -eq 1 ]]; then
  if ! command -v kpackagetool6 >/dev/null 2>&1; then
    echo "kpackagetool6 not available — cannot --install" >&2
    exit 1
  fi
  echo "==> Installing into ~/.local/share/plasma/plasmoids/"
  kpackagetool6 -t Plasma/Applet -i "$TARBALL" || \
    kpackagetool6 -t Plasma/Applet -u "$TARBALL"
  echo "Done. Restart Plasma (plasmashell --replace &) and add the widget."
fi
