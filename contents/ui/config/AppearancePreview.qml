// AppearancePreview — a live preview using the REAL panel component
// (PLAN_REDISENO_UI_KDE.md §7.4 / Fase 7).
//
// Previously the appearance page only showed six colour swatches, which told
// the user nothing about how the widget actually looks. This preview mounts
// the real PanelQuotaIndicator with a canned provider so the user sees the
// exact panel representation (ring/bar/text + icon + percent + state) react to
// their choices, plus a tiny popup silhouette. It is a presenter only — it
// takes the same cfg values the page edits.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."
import "../components"
import "../UsageUiModel.js" as Model

Item {
    id: root

    // Mirror the cfg_ values the page is editing, so the preview updates live.
    property string compactStyle: "bar"
    property color accent: Kirigami.Theme.highlightColor
    property bool showIcon: true
    property bool showPercent: true
    property bool showName: false
    property int barHeight: 6
    property int iconSize: 22
    property int circleSize: 18
    property int asciiCells: 8

    // A canned provider so the meter has something real to draw. remaining=53%.
    readonly property var sampleProvider: ({
        name: "Z.ai",
        brandIconPath: "",
        accentColor: root.accent,
        state: 1,
        available: true,
        enabled: true,
        statusMessage: "",
        lastUpdated: new Date(Date.now() - 90000),
        limits: [{
            label: "Weekly", used: 47, total: 100, unit: "%",
            resetDescription: "resets in 1 d 20 h",
            percent: 47, remainingPercent: 53
        }]
    })

    implicitHeight: previewCol.implicitHeight

    ColumnLayout {
        id: previewCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: uiTokens.spacingXs

        PlasmaComponents.Label {
            text: i18n("Preview")
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: uiTokens.mutedTextColor
        }

        // The real panel indicator, shown at a realistic panel height.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            radius: uiTokens.radiusSm
            color: Qt.rgba(uiTokens.textColor.r, uiTokens.textColor.g, uiTokens.textColor.b, 0.04)
            border.width: 1
            border.color: uiTokens.dividerColor

            PanelQuotaIndicator {
                anchors.centerIn: parent
                // Give it a sensible fixed footprint so the preview is stable.
                width: Math.min(parent.width - 16, 240)
                height: parent.height - 4
                provider: root.sampleProvider
                accent: root.accent
                meterStyle: root.compactStyle
                showIcon: root.showIcon
                showPercent: root.showPercent
                showName: root.showName
                barHeight: root.barHeight
                iconSize: root.iconSize
                circleSize: root.circleSize
                asciiCells: root.asciiCells
            }
        }

        // Tiny popup silhouette: header + a sample row, to hint at the popup.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: popupSil.implicitHeight + uiTokens.padSm * 2
            radius: uiTokens.radiusMd
            color: Qt.rgba(uiTokens.textColor.r, uiTokens.textColor.g, uiTokens.textColor.b, 0.04)
            border.width: 1
            border.color: uiTokens.dividerColor

            ColumnLayout {
                id: popupSil
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: uiTokens.padSm
                spacing: uiTokens.spacingXs

                PlasmaComponents.Label {
                    text: i18n("AI Usage")
                    font.weight: Font.DemiBold
                }
                PlasmaComponents.Label {
                    text: i18n("1 provider · updated just now")
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: uiTokens.mutedTextColor
                }

                // One sample limit row with a brand-coloured bar.
                RowLayout {
                    Layout.fillWidth: true
                    spacing: uiTokens.spacingXs
                    PlasmaComponents.Label {
                        text: "Weekly"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        Layout.fillWidth: true
                    }
                    PlasmaComponents.Label {
                        text: "53% left"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        font.weight: Font.DemiBold
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 6
                    radius: 3
                    color: uiTokens.dividerColor
                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: parent.width * 0.53
                        radius: parent.radius
                        color: root.accent
                    }
                }
            }
        }
    }

    UiTokens { id: uiTokens }
}
