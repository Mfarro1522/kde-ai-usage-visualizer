import QtQuick
import QtQuick.Templates as T

T.Switch {
    id: control

    implicitWidth: implicitIndicatorWidth + leftPadding + rightPadding
        + (text.length > 0 ? implicitContentWidth + spacing : 0)
    implicitHeight: Math.max(implicitContentHeight, implicitIndicatorHeight) + topPadding + bottomPadding
    padding: 3
    spacing: 7
    hoverEnabled: true

    indicator: Rectangle {
        implicitWidth: 36
        implicitHeight: 18
        x: control.leftPadding
        y: control.topPadding + (control.availableHeight - height) / 2
        radius: height / 2
        color: control.checked ? control.palette.highlight : Qt.alpha(control.palette.windowText, 0.15)
        border.width: 1
        border.color: control.checked || control.hovered || control.visualFocus
            ? control.palette.highlight : Qt.alpha(control.palette.windowText, 0.3)
        Behavior on color { ColorAnimation { duration: 120 } }

        Rectangle {
            width: 18
            height: 18
            radius: 9
            x: control.visualPosition * (parent.width - width)
            color: control.palette.button
            border.width: 1
            border.color: parent.border.color
            Behavior on x { NumberAnimation { duration: 120 } }
        }
    }
    contentItem: Text {
        leftPadding: control.indicator.width + control.spacing
        text: control.text
        font: control.font
        color: control.palette.windowText
        verticalAlignment: Text.AlignVCenter
    }
}
