import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.kirigami as Kirigami

Rectangle {
    id: card

    property var provider
    property bool isSelected: false

    signal switchTo()

    readonly property int st: provider ? provider.state : 3
    readonly property bool isUnavailable: st === 3
    readonly property bool isError: st === 2
    readonly property bool hasData: provider && provider.limits && provider.limits.length > 0

    implicitHeight: col.implicitHeight + 32
    radius: 8
    opacity: isUnavailable ? 0.75 : 1.0
    color: Qt.darker(Kirigami.Theme.backgroundColor, isSelected ? 1.05 : 1.10)
    border.color: isSelected ? (provider ? provider.accentColor : Kirigami.Theme.highlightColor)
                              : Qt.rgba(1, 1, 1, 0.08)
    border.width: isSelected ? 2 : 1

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 16
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Kirigami.Icon {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                source: (card.provider && card.provider.brandIconPath && card.provider.brandIconPath.length > 0)
                        ? card.provider.brandIconPath
                        : "preferences-system-network"
            }

            Label {
                text: card.provider ? card.provider.name : ""
                font.weight: Font.DemiBold
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 1
                color: card.provider ? card.provider.accentColor : Kirigami.Theme.textColor
                Layout.fillWidth: true
            }

            // Status chip
            Rectangle {
                visible: card.isUnavailable || card.isError || (!card.hasData && card.st === 0)
                radius: 4
                color: card.isUnavailable
                       ? Qt.rgba(0.5, 0.5, 0.6, 0.35)
                       : (card.isError ? Qt.rgba(0.9, 0.3, 0.3, 0.35) : Qt.rgba(0.4, 0.5, 0.9, 0.3))
                implicitHeight: chipLabel.implicitHeight + 4
                implicitWidth: chipLabel.implicitWidth + 10
                Label {
                    id: chipLabel
                    anchors.centerIn: parent
                    text: card.isUnavailable
                          ? (card.provider && card.provider.statusMessage && card.provider.statusMessage.length
                             ? card.provider.statusMessage
                             : i18n("Coming soon"))
                          : (card.isError ? i18n("Error") : i18n("Loading…"))
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 180)
                }
            }

            Label {
                visible: card.hasData
                text: Math.round(card.provider.limits[0].remainingPercent) + "% left"
                font.weight: Font.DemiBold
                color: card.provider ? card.provider.accentColor : Kirigami.Theme.textColor
            }
        }

        Repeater {
            model: card.hasData ? card.provider.limits : []
            delegate: ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        text: modelData.label
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: Kirigami.Theme.textColor
                        opacity: 0.8
                    }
                    Item { Layout.fillWidth: true }
                    Label {
                        text: Math.round(modelData.remainingPercent) + "% left"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        font.weight: Font.DemiBold
                        color: card.provider ? card.provider.accentColor : Kirigami.Theme.textColor
                    }
                }

                CapsuleBar {
                    Layout.fillWidth: true
                    fraction: modelData.remainingPercent / 100
                    accent: card.provider ? card.provider.accentColor : "#7A69DB"
                }

                Label {
                    text: modelData.resetDescription
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.textColor
                    opacity: 0.6
                    visible: modelData.resetDescription && modelData.resetDescription.length > 0
                }
            }
        }

        Label {
            visible: !card.hasData && card.provider && card.provider.statusMessage.length > 0 && !card.isUnavailable
            text: card.provider ? card.provider.statusMessage : ""
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: Kirigami.Theme.textColor
            opacity: 0.65
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: card.isSelected ? Qt.ArrowCursor : Qt.PointingHandCursor
        enabled: !card.isSelected
        onClicked: card.switchTo()
    }
}
