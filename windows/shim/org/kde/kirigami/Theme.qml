// Windows stand-in for Kirigami.Theme.
//
// Base colours come from the application palette, which windows/src/theme.cpp
// sets to Breeze Light / Breeze Dark following the Windows app mode. The
// semantic colours below are the same in both Breeze variants.
pragma Singleton

import QtQuick

QtObject {
    id: theme

    readonly property SystemPalette _active: SystemPalette { colorGroup: SystemPalette.Active }
    readonly property SystemPalette _disabled: SystemPalette { colorGroup: SystemPalette.Disabled }

    readonly property color textColor: _active.windowText
    readonly property color disabledTextColor: _disabled.windowText
    readonly property color backgroundColor: _active.window
    readonly property color highlightColor: _active.highlight
    readonly property color highlightedTextColor: _active.highlightedText

    readonly property color positiveTextColor: "#27ae60"
    readonly property color neutralTextColor: "#f67400"
    readonly property color negativeTextColor: "#da4453"

    readonly property font defaultFont: Qt.font({ family: Application.font.family, pixelSize: 13 })
    readonly property font smallFont: Qt.font({ family: Application.font.family, pixelSize: 12 })
}
