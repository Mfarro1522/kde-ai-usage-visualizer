import QtQuick

// Capsule-shaped horizontal progress bar (CodexBar-style).
// fraction: 0..1, accent: brand color, track: dimmed bg.
Item {
    id: capsule

    property real fraction: 0.0
    property color accent: "#7A69DB"
    property color track: Qt.rgba(1, 1, 1, 0.22)

    implicitHeight: 6

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: capsule.track
    }

    Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Math.max(0, Math.min(1, capsule.fraction)) * parent.width
        radius: height / 2
        color: capsule.accent
        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
    }
}