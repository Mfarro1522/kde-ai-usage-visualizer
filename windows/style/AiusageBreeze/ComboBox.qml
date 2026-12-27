import QtQuick
import QtQuick.Controls.impl
import QtQuick.Templates as T

T.ComboBox {
    id: control

    implicitWidth: Math.max(140, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: 30
    leftPadding: 10
    rightPadding: 30
    hoverEnabled: true

    delegate: T.ItemDelegate {
        id: item
        required property var model
        required property int index

        width: ListView.view.width
        height: 28
        leftPadding: 10
        rightPadding: 10
        hoverEnabled: true
        highlighted: control.highlightedIndex === index
        contentItem: Text {
            text: item.model[control.textRole] ?? ""
            font.family: control.font.family
            font.pixelSize: control.font.pixelSize
            font.weight: control.currentIndex === item.index ? Font.DemiBold : Font.Normal
            color: control.palette.text
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 4
            color: item.highlighted ? Qt.alpha(control.palette.highlight, 0.3) : "transparent"
        }
    }
    indicator: IconImage {
        x: control.width - width - 9
        y: (control.height - height) / 2
        width: 14
        height: 14
        sourceSize: Qt.size(14, 14)
        name: "go-down"
        color: control.palette.buttonText
    }
    contentItem: Text {
        text: control.displayText
        font: control.font
        color: control.palette.buttonText
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: ControlFrame {
        control: control
        down: control.down
    }
    popup: T.Popup {
        y: control.height + 2
        width: control.width
        height: Math.min(contentItem.implicitHeight + 8, control.Window.height - 16)
        margins: 8
        padding: 4
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: control.delegateModel
            currentIndex: control.highlightedIndex
            boundsBehavior: Flickable.StopAtBounds
        }
        background: Rectangle {
            radius: 6
            color: control.palette.base
            border.width: 1
            border.color: Qt.alpha(control.palette.windowText, 0.25)
        }
    }
}
