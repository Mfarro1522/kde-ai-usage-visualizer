#!/usr/bin/env bash
# Extraction script for translatable strings (KDE ECM i18n flow).
# Invoked by kdesrc_build / KDE's translation infrastructure. It gathers
# i18n()/i18nc()/i18np() calls from QML and C++ so msgmerge can build the
# catalog template (.pot).
#
# The QML files live under contents/ui and the C++ plugin under src.
set -e

# QML UI (the bulk of user-visible strings).
$EXTRACT_ATTR *.qml \
    contents/ui/*.qml \
    contents/ui/components/*.qml \
    contents/ui/config/*.qml \
    >> rc.cpp || true

# C++ sources (status messages etc.).
$EXTRACT_CPP \
    src/provider.cpp \
    src/providerregistry.cpp \
    >> rc.cpp || true

# Plasma metadata/service files may carry translatable Name/Comment, but this
# applet's metadata.json is JSON (not desktop); skip it.
