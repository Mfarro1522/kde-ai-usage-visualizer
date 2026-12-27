#!/usr/bin/env bash
# Build the prebuilt Linux package that install.sh (repository root) downloads.
#
#   ./scripts/package-linux.sh     → dist/kde-ai-usage-visualizer-linux-<arch>.tar.gz
#
# Not to be confused with package-plasmoid.sh, which makes the KDE Store tarball
# without the C++ plugin. Build this on the OLDEST supported distro: a plugin
# built with a newer Qt does not load on an older one (see release.yml).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

BUILD=build-package
STAGE="$BUILD/stage"
OUT="dist/kde-ai-usage-visualizer-linux-$(uname -m).tar.gz"

cmake -B "$BUILD" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr \
  -DAIUSAGE_QMLDIR=lib/qt6/qml
cmake --build "$BUILD" -j"$(nproc)"
rm -rf "$STAGE"
cmake --install "$BUILD" --prefix "$PWD/$STAGE" --strip

install -D -m 644 scripts/lib/plasmashell-restart.sh "$STAGE/scripts/lib/plasmashell-restart.sh"
install -m 755 install.sh "$STAGE/install.sh"
install -m 644 LICENSE NOTICE "$STAGE/"
test -f "$STAGE/lib/qt6/qml/io/github/mfarro1522/aiusage/libaiusage_qmlplugin.so"
test -f "$STAGE/share/plasma/plasmoids/io.github.mfarro1522.aiusage/metadata.json"

mkdir -p dist
tar -czf "$OUT" --owner=0 --group=0 -C "$STAGE" .
echo "Wrote $OUT"
