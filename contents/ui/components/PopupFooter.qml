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
    signal recoverRequested()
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
            id: recoverButton
            text: i18n("Recover")
            icon.name: "system-reboot"
            // Always enabled: this is the escape hatch for a stuck cycle, so it
            // must remain clickable precisely when refreshBusy is pegged true.
            enabled: true
            background: Rectangle {
                radius: uiTokens.radiusSm
                color: recoverButton.pressed
                       ? Qt.rgba(uiTokens.highlightColor.r, uiTokens.highlightColor.g, uiTokens.highlightColor.b, 0.30)
                       : (recoverButton.hovered
                          ? Qt.rgba(uiTokens.highlightColor.r, uiTokens.highlightColor.g, uiTokens.highlightColor.b, 0.16)
                          : uiTokens.surfaceWash)
                border.width: recoverButton.activeFocus || recoverButton.hovered ? 1 : 0
                border.color: recoverButton.activeFocus
                             ? uiTokens.highlightColor
                             : Qt.rgba(uiTokens.textColor.r, uiTokens.textColor.g, uiTokens.textColor.b, 0.16)
            }
            // Abort any provider stuck in Loading and start a fresh cycle.
            onClicked: root.recoverRequested()
            QQC2.ToolTip.text: i18n("Force-recover stuck providers and refresh")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 400
            Accessible.name: i18n("Recover quotas")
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
