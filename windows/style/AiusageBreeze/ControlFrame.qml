// The flat, rounded frame that Breeze draws around most controls.
import QtQuick

Rectangle {
    id: frame

    required property Item control
    property bool flat: false
    property bool down: false
    property color base: control.palette.button

    readonly property color _accent: control.palette.highlight
    readonly property color _ink: control.palette.windowText

    function _mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
    }

    radius: 5
    color: down ? _mix(base, _accent, 0.35)
         : flat ? (control.hovered ? Qt.rgba(_accent.r, _accent.g, _accent.b, 0.15) : "transparent")
         : base
    border.width: flat && !control.hovered && !control.visualFocus && !down ? 0 : 1
    border.color: control.enabled && (control.hovered || control.visualFocus || down)
        ? _accent : Qt.rgba(_ink.r, _ink.g, _ink.b, 0.25)
    opacity: control.enabled ? 1 : 0.6
}
