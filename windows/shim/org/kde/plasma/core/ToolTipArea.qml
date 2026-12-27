// Windows stand-in for PlasmaCore.ToolTipArea.
import QtQuick
import QtQuick.Controls as QQC2

Item {
    id: root
    property string mainText: ""
    property string subText: ""

    HoverHandler { id: hover }
    QQC2.ToolTip.visible: hover.hovered && (mainText.length > 0 || subText.length > 0)
    QQC2.ToolTip.delay: 500
    QQC2.ToolTip.text: subText.length > 0 ? mainText + "\n" + subText : mainText
}
