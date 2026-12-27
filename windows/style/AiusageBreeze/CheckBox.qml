import QtQuick
import QtQuick.Templates as T

T.CheckBox {
    id: control

    implicitWidth: implicitContentWidth + leftPadding + rightPadding
    implicitHeight: Math.max(implicitContentHeight, implicitIndicatorHeight) + topPadding + bottomPadding
    padding: 3
    spacing: 7
    hoverEnabled: true

    indicator: Rectangle {
        implicitWidth: 18
        implicitHeight: 18
        x: control.leftPadding
        y: control.topPadding + (control.availableHeight - height) / 2
        radius: 4
        color: control.checked ? Qt.alpha(control.palette.highlight, 0.3) : control.palette.base
        border.width: 1
        border.color: control.checked || control.hovered || control.visualFocus
            ? control.palette.highlight : Qt.alpha(control.palette.windowText, 0.35)
        opacity: control.enabled ? 1 : 0.6

        Canvas {
            anchors.fill: parent
            visible: control.checked
            property color ink: control.palette.windowText
            onInkChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 1).toString()
                ctx.lineWidth = 1.8
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.moveTo(4.5, 9.5)
                ctx.lineTo(7.8, 12.6)
                ctx.lineTo(13.5, 5.8)
                ctx.stroke()
            }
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
