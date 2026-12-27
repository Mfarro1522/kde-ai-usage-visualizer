import QtQuick
import QtQuick.Templates as T

T.TextField {
    id: control

    implicitWidth: 160
    implicitHeight: 30
    leftPadding: 8
    rightPadding: 8
    hoverEnabled: true
    color: palette.text
    placeholderTextColor: palette.placeholderText
    selectionColor: palette.highlight
    selectedTextColor: palette.highlightedText
    verticalAlignment: TextInput.AlignVCenter

    Text {
        anchors.fill: parent
        anchors.leftMargin: control.leftPadding
        anchors.rightMargin: control.rightPadding
        visible: control.length === 0 && control.preeditText.length === 0
        text: control.placeholderText
        font: control.font
        color: control.placeholderTextColor
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: 5
        color: control.palette.base
        border.width: 1
        border.color: control.activeFocus || control.hovered
            ? control.palette.highlight : Qt.alpha(control.palette.windowText, 0.25)
    }
}
