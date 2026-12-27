import QtQuick
import QtQuick.Controls.impl
import QtQuick.Templates as T

T.Button {
    id: control

    implicitWidth: Math.max(implicitBackgroundWidth, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(implicitBackgroundHeight, implicitContentHeight + topPadding + bottomPadding)
    horizontalPadding: 10
    verticalPadding: 5
    spacing: 6
    hoverEnabled: true
    icon.width: 16
    icon.height: 16
    icon.color: palette.buttonText

    contentItem: IconLabel {
        spacing: control.spacing
        mirrored: control.mirrored
        display: control.display
        icon: control.icon
        text: control.text
        font: control.font
        color: control.palette.buttonText
    }
    background: ControlFrame {
        implicitHeight: 28
        control: control
        flat: control.flat
        down: control.down || control.checked
    }
}
