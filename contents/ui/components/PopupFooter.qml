// PopupFooter — native action bar at the bottom of the popup
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 5).
//
// Uses native Qt Quick Controls buttons for interaction and accessibility,
// while supplying a theme-derived glass surface so the active Plasma style
// does not render an opaque grey pill over the popup. Refresh is disabled
// while a cycle is running to prevent duplicate activations; the settings
// action opens the config dialog.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."

ColumnLayout {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    property bool refreshing: false
    property bool noProviders: false

    signal refreshRequested()
    signal configureRequested()

    spacing: uiTokens.spacingSm

    // Native separator (theme-coloured, never a hardcoded line).
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        visible: footerRow.visible
        color: uiTokens.dividerColor
    }

    RowLayout {
        id: footerRow
        Layout.fillWidth: true
        spacing: uiTokens.spacingSm

        PlasmaComponents.Button {
            id: refreshButton
            text: i18n("Refresh")
            icon.name: "view-refresh"
            enabled: !root.refreshing
            background: Rectangle {
                radius: uiTokens.radiusSm
                color: !refreshButton.enabled
                       ? Qt.rgba(uiTokens.textColor.r, uiTokens.textColor.g, uiTokens.textColor.b, 0.04)
                       : (refreshButton.pressed
                          ? Qt.rgba(uiTokens.highlightColor.r, uiTokens.highlightColor.g, uiTokens.highlightColor.b, 0.30)
                          : (refreshButton.hovered
                             ? Qt.rgba(uiTokens.highlightColor.r, uiTokens.highlightColor.g, uiTokens.highlightColor.b, 0.16)
                             : uiTokens.surfaceWash))
                border.width: refreshButton.activeFocus || refreshButton.hovered ? 1 : 0
                border.color: refreshButton.activeFocus
                             ? uiTokens.highlightColor
                             : Qt.rgba(uiTokens.textColor.r, uiTokens.textColor.g, uiTokens.textColor.b, 0.16)
            }
            // The header already shows a busy state; here we just prevent
            // duplicate triggers and keep the last good value intact.
            onClicked: root.refreshRequested()
            QQC2.ToolTip.text: root.refreshing ? i18n("Updating…") : i18n("Refresh all providers")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 400
            Accessible.name: i18n("Refresh quotas")
        }

        Item { Layout.fillWidth: true }

        PlasmaComponents.Button {
            id: configureButton
            text: i18n("Configure…")
            icon.name: "configure"
            background: Rectangle {
                radius: uiTokens.radiusSm
                color: configureButton.pressed
                       ? Qt.rgba(uiTokens.highlightColor.r, uiTokens.highlightColor.g, uiTokens.highlightColor.b, 0.30)
                       : (configureButton.hovered
                          ? Qt.rgba(uiTokens.highlightColor.r, uiTokens.highlightColor.g, uiTokens.highlightColor.b, 0.16)
                          : uiTokens.surfaceWash)
                border.width: configureButton.activeFocus || configureButton.hovered ? 1 : 0
                border.color: configureButton.activeFocus
                             ? uiTokens.highlightColor
                             : Qt.rgba(uiTokens.textColor.r, uiTokens.textColor.g, uiTokens.textColor.b, 0.16)
            }
            onClicked: root.configureRequested()
            QQC2.ToolTip.text: i18n("Open settings")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 400
            Accessible.name: i18n("Open settings")
        }
    }

    // Recovery message when there are no enabled providers at all — a
    // single, clear, actionable line rather than leaving the popup empty.
    PlasmaComponents.Label {
        Layout.fillWidth: true
        visible: root.noProviders
        text: i18n("No providers enabled. Open settings to turn some on.")
        color: uiTokens.mutedTextColor
        wrapMode: Text.WordWrap
        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
    }

    UiTokens { id: uiTokens }
}
