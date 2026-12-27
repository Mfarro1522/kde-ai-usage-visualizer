// PopupHeader — title row + aggregate sync-health subtitle for the popup
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 3).
//
// It answers "when was this last refreshed and is the picture complete?"
// conservatively:
//   • the reported age reflects the OLDEST data we are showing, never the
//     newest, so we never print "synced now" when only one of three providers
//     updated;
//   • partial sync (some providers failed / still loading / unavailable) is
//     surfaced as text, not just colour;
//   • a native ToolButton triggers refresh and is disabled while a cycle is
//     running, without clearing the last good value (handled by the caller).
//
// Pure presenter: takes enabledProviders, a busy hint and a refresh signal.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."
import "../UsageUiModel.js" as Model

ColumnLayout {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    property var enabledProviders: []      // list of Provider gadgets
    property bool refreshing: false        // a refresh cycle is in progress
    property bool showTitle: true

    signal refreshRequested()

    // ── Derived aggregate health ────────────────────────────────────────
    readonly property var health: Model.freshness(enabledProviders, Date.now())
    readonly property string ageText: {
        var f = root.health
        if (f.dataCount === 0) return ""
        var parts = Model.ageParts(f.ageMs)
        if (parts.unit === "now") return i18n("updated just now")
        if (parts.unit === "minutes") return i18n("updated %1m ago", parts.value)
        if (parts.unit === "hours") return i18n("updated %1h ago", parts.value)
        return i18n("updated %1d ago", parts.value)
    }
    readonly property string subtitle: {
        var f = root.health
        var bits = []
        // Provider count — pluralised.
        bits.push(i18np("1 provider", "%1 providers", f.enabledCount))
        // Use the registry's real cycle state. Providers with cached values
        // are intentionally classified as active while they refresh, so the
        // aggregate health alone cannot explain a visible spinner.
        if (root.refreshing)
            return bits.join(" · ") + " · " + i18n("updating quotas…")
        if (f.anyError && f.dataCount === 0)
            return bits.join(" · ") + " · " + i18n("refresh failed")
        if (f.dataCount > 0) {
            bits.push(root.ageText)
            if (f.partial) {
                if (f.anyError) bits.push(i18ncp("partial sync", "1 failed", "%1 failed", f.errorCount))
                else if (f.anyLoading) bits.push(i18n("syncing…"))
                else bits.push(i18nc("not all providers have data", "partial"))
            }
        }
        return bits.join(" · ")
    }

    spacing: 2

    // ── Title + refresh action ──────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: 0

        PlasmaComponents.Label {
            visible: root.showTitle
            text: i18n("AI Usage")
            font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 2
            font.weight: Font.DemiBold
            Layout.fillWidth: true
            // Wrap is unnecessary for a short fixed title; keeps it on one line.
            elide: Text.ElideRight
        }

        QQC2.ToolButton {
            icon.name: "view-refresh"
            text: i18n("Refresh")
            display: QQC2.AbstractButton.IconOnly
            enabled: !root.refreshing
            // Discreet busy state: spin the icon area instead of erasing data.
            QQC2.BusyIndicator {
                anchors.centerIn: parent
                visible: root.refreshing
                running: visible
                implicitWidth: Math.min(parent.width - 4, 16)
                implicitHeight: implicitWidth
            }
            onClicked: root.refreshRequested()
            QQC2.ToolTip.text: root.refreshing ? i18n("Updating…") : i18n("Refresh now")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 400
            Accessible.name: root.refreshing ? i18n("Updating quotas") : i18n("Refresh quotas")
        }
    }

    // ── Subtitle ────────────────────────────────────────────────────────
    PlasmaComponents.Label {
        Layout.fillWidth: true
        text: root.subtitle
        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
        color: {
            var f = root.health
            // Severity as text colour only when the whole picture is bad;
            // a single failed provider among good data stays neutral (the
            // "partial · 1 failed" word already conveys it).
            if (f.dataCount === 0 && f.anyError) return uiTokens.negativeColor
            if (f.dataCount === 0 && f.anyLoading) return uiTokens.mutedTextColor
            return uiTokens.mutedTextColor
        }
        elide: Text.ElideRight
    }

    // Small status dot prefixed to the subtitle to convey partial/error at a
    // glance without being colour-only (the text always accompanies it).
    UiTokens { id: uiTokens }
}
