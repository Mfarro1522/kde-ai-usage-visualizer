// PopupFooter — native action bar at the bottom of the popup
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 5).
//
// Replaces the custom GlassButton with native Qt Quick Controls buttons so
// hover/pressed/focus/disabled styling comes from the active Plasma style
// (and its translucency), not from hand-rolled alpha rectangles. Refresh is
// disabled while a cycle is running to prevent duplicate activations; the
// settings action opens the config dialog.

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
            text: i18n("Refresh")
            icon.name: "view-refresh"
            enabled: !root.refreshing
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
            text: i18n("Configure…")
            icon.name: "configure"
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
