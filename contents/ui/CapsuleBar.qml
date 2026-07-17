import QtQuick
import org.kde.kirigami as Kirigami

// Capsule-shaped horizontal progress bar (CodexBar-style).
// fraction: 0..1, accent: brand color, track: theme-aware dimmed bg.
Item {
    id: capsule

    property real fraction: 0.0
    property color accent: Kirigami.Theme.highlightColor
    property color track: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.15)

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