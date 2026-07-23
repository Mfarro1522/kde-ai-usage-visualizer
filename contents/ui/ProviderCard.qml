import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

Rectangle {
    id: card

    property var provider
    property int providerIndex: 0
    property color accentOverride: "transparent"
    property bool isSelected: false
    property string meterStyle: (Plasmoid.configuration.expanded_meter || "bar")
    property bool showResets: Plasmoid.configuration.expanded_show_resets !== false
    property bool dense: !!Plasmoid.configuration.expanded_dense
    property int cardRadius: Plasmoid.configuration.card_radius || 8
    property bool showBorder: Plasmoid.configuration.show_border !== false

    signal switchTo()

    readonly property int st: provider ? provider.state : 3
    readonly property bool isUnavailable: st === 3
    readonly property bool isError: st === 2
    readonly property bool hasData: provider && provider.limits && provider.limits.length > 0
    readonly property color brand: {
        if (accentOverride && accentOverride !== Qt.rgba(0, 0, 0, 0)
                && String(accentOverride) !== "#00000000"
                && String(accentOverride) !== "transparent")
            return accentOverride
        return provider ? provider.accentColor : Kirigami.Theme.highlightColor
    }

    implicitHeight: col.implicitHeight + (dense ? 16 : 32)
    radius: cardRadius
    opacity: isUnavailable ? 0.75 : 1.0
    // Semi-transparent surfaces so the Plasma dialog blur shows through.
    // Selection uses highlight tint; idle cards use a light text-color wash.
    color: isSelected
           ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
           : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
    border.color: isSelected ? Kirigami.Theme.highlightColor
                  : (showBorder
                     ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
                     : "transparent")
    border.width: isSelected ? 2 : (showBorder ? 1 : 0)

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: dense ? 10 : 16
        spacing: dense ? 4 : 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Kirigami.Icon {
                Layout.preferredWidth: dense ? 16 : 20
                Layout.preferredHeight: dense ? 16 : 20
                source: (card.provider && card.provider.brandIconPath && card.provider.brandIconPath.length > 0)
                        ? card.provider.brandIconPath
                        : "preferences-system-network"
            }

            Label {
                text: card.provider ? card.provider.name : ""
                font.weight: Font.DemiBold
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + (dense ? 0 : 1)
                color: card.brand
                Layout.fillWidth: true
            }

            Rectangle {
                visible: card.isUnavailable || card.isError || (!card.hasData && card.st === 0)
                radius: 4
                color: card.isUnavailable
                       ? Qt.rgba(Kirigami.Theme.disabledTextColor.r, Kirigami.Theme.disabledTextColor.g, Kirigami.Theme.disabledTextColor.b, 0.25)
                       : (card.isError
                          ? Qt.rgba(Kirigami.Theme.negativeTextColor.r, Kirigami.Theme.negativeTextColor.g, Kirigami.Theme.negativeTextColor.b, 0.25)
                          : Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.25))
                implicitHeight: chipLabel.implicitHeight + 4
                implicitWidth: Math.min(chipLabel.implicitWidth + 10, 200)
                Label {
                    id: chipLabel
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 180)
                    text: card.isUnavailable
                          ? (card.provider && card.provider.statusMessage && card.provider.statusMessage.length
                             ? card.provider.statusMessage
                             : i18n("Coming soon"))
                          : (card.isError ? i18n("Error") : i18n("Loading…"))
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                    color: card.isUnavailable
                           ? Kirigami.Theme.disabledTextColor
                           : (card.isError ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor)
                    elide: Text.ElideRight
                }
            }

            Label {
                visible: card.hasData
                text: i18n("%1% left", Math.round(card.provider.limits[0].remainingPercent))
                font.weight: Font.DemiBold
                color: card.brand
            }
        }

        // list / dense single-line meters for all windows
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
                        text: i18n("%1% left", Math.round(modelData.remainingPercent))
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        font.weight: Font.DemiBold
                        color: card.brand
                    }
                }

                UsageMeter {
                    Layout.fillWidth: true
                    Layout.preferredHeight: implicitHeight
                    fraction: modelData.remainingPercent / 100
                    accent: card.brand
                    style: card.meterStyle
                    barHeight: card.dense ? 4 : 6
                    circleSize: card.dense ? 14 : 18
                    asciiCells: Plasmoid.configuration.ascii_width || 10
                }

                Label {
                    text: modelData.resetDescription
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.textColor
                    opacity: 0.6
                    visible: card.showResets && modelData.resetDescription && modelData.resetDescription.length > 0
                }
            }
        }

        // "Updated 3m ago" hint — surfaces the cache timestamp so the user
        // knows whether the number is fresh or carried over from a previous
        // successful fetch (e.g. when offline).
        Label {
            visible: card.hasData && card.provider && card.provider.lastUpdated
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
            color: Kirigami.Theme.textColor
            opacity: 0.5
            text: {
                if (!card.provider || !card.provider.lastUpdated) return ""
                const secs = Math.floor((Date.now() - card.provider.lastUpdated.getTime()) / 1000)
                if (secs < 60) return i18n("updated just now")
                if (secs < 3600) return i18n("updated %1m ago", Math.floor(secs / 60))
                if (secs < 86400) return i18n("updated %1h ago", Math.floor(secs / 3600))
                return i18n("updated %1d ago", Math.floor(secs / 86400))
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
