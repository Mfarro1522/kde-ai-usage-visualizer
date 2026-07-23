// Compact, dismissible warning for the tightest quota across all providers.
// Detailed values already live in ProviderDetail, so this component only
// surfaces the provider and percentage that need attention.

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."
import "../UsageUiModel.js" as Model

Item {
    id: root

    property var enabledProviders: []

    signal configureRequested()

    readonly property var winner: Model.globalTightest(enabledProviders)
    readonly property var health: Model.freshness(enabledProviders, Date.now())
    readonly property bool hasData: winner !== null
    readonly property string severityLevel: hasData
        ? Model.severity(winner.remainingPercent) : "normal"
    readonly property string warningKey: hasData
        ? winner.provider.name + ":" + Model.roundedPercent(winner.remainingPercent)
        : ""
    property string dismissedWarningKey: ""
    readonly property bool warningVisible: hasData
        && severityLevel !== "normal"
        && warningKey !== dismissedWarningKey

    visible: !hasData || warningVisible || health.partial
    implicitHeight: body.implicitHeight

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: uiTokens.spacingXs

        // Empty and recovery states still need an actionable explanation.
        Item {
            Layout.fillWidth: true
            visible: !root.hasData
            Layout.preferredHeight: visible ? emptyRow.implicitHeight : 0

            RowLayout {
                id: emptyRow
                anchors.fill: parent
                spacing: uiTokens.spacingSm

                Kirigami.Icon {
                    Layout.preferredWidth: uiTokens.iconSm
                    Layout.preferredHeight: uiTokens.iconSm
                    source: root.health.anyError
                        ? "data-error" : "preferences-system-network"
                    Layout.alignment: Qt.AlignVCenter
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: root.health.anyError
                            ? i18n("Couldn't refresh quotas")
                            : i18n("No provider data yet")
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: root.health.anyError
                            ? i18n("Check your connection and try again.")
                            : i18n("Enable a provider in Settings to see usage.")
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: uiTokens.mutedTextColor
                        wrapMode: Text.WordWrap
                    }
                }
                PlasmaComponents.Button {
                    text: i18n("Configure…")
                    icon.name: "configure"
                    visible: !root.health.anyError
                    onClicked: root.configureRequested()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.warningVisible
                ? warningRow.implicitHeight + uiTokens.spacingSm * 2 : 0
            visible: root.warningVisible
            radius: uiTokens.radiusSm
            color: Qt.rgba(uiTokens.negativeColor.r,
                           uiTokens.negativeColor.g,
                           uiTokens.negativeColor.b, 0.14)
            border.width: 1
            border.color: Qt.rgba(uiTokens.negativeColor.r,
                                  uiTokens.negativeColor.g,
                                  uiTokens.negativeColor.b, 0.35)

            RowLayout {
                id: warningRow
                anchors.fill: parent
                anchors.leftMargin: uiTokens.padSm
                anchors.rightMargin: uiTokens.spacingXs
                anchors.topMargin: uiTokens.spacingSm
                anchors.bottomMargin: uiTokens.spacingSm
                spacing: uiTokens.spacingSm

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: root.hasData
                        ? i18nc("provider and remaining quota", "%1 %2%",
                                root.winner.provider.name,
                                Model.roundedPercent(root.winner.remainingPercent))
                        : ""
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    color: uiTokens.textColor
                }

                QQC2.ToolButton {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    flat: true
                    icon.name: "window-close"
                    display: QQC2.AbstractButton.IconOnly
                    Accessible.name: i18n("Dismiss warning")
                    QQC2.ToolTip.text: Accessible.name
                    QQC2.ToolTip.visible: hovered
                    onClicked: root.dismissedWarningKey = root.warningKey
                }
            }
        }

        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: root.hasData && root.health.partial
            text: i18ncp("some providers failed",
                         "%1 provider could not be refreshed",
                         "%1 providers could not be refreshed",
                         root.health.errorCount)
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
            color: uiTokens.mutedTextColor
            wrapMode: Text.WordWrap
        }
    }

    UiTokens { id: uiTokens }
}
