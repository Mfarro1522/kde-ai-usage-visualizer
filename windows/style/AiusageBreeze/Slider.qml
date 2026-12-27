import QtQuick
import QtQuick.Templates as T

T.Slider {
    id: control

    implicitWidth: 180
    implicitHeight: 24
    padding: 2
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5

    background: Rectangle {
        x: control.leftPadding
        y: control.topPadding + (control.availableHeight - height) / 2
        width: control.availableWidth
        height: 6
        radius: 3
        color: Qt.alpha(control.palette.windowText, 0.2)
        Rectangle {
            width: control.handle.x + control.handle.width / 2 - parent.x
            height: parent.height
            radius: 3
            color: control.palette.highlight
        }
    }
    handle: Rectangle {
        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)
        y: control.topPadding + (control.availableHeight - height) / 2
        width: 20
        height: 20
        radius: 10
        color: control.palette.button
        border.width: 1
        border.color: control.pressed || control.hovered || control.visualFocus
            ? control.palette.highlight : Qt.alpha(control.palette.windowText, 0.35)
    }
}
