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
    windows/qml/*.qml \
    >> rc.cpp || true

# C++ sources (status messages etc.). Extract ALL provider/plugin sources so
# every setStatusMessage()/fail() string enters the catalog template (ARQ-05:
# previously only 2 of 13 C++ files were harvested, so most status messages
# were invisible to translators).
$EXTRACT_CPP src/*.cpp windows/src/*.cpp >> rc.cpp || true

# Plasma metadata/service files may carry translatable Name/Comment, but this
# applet's metadata.json is JSON (not desktop); skip it.
