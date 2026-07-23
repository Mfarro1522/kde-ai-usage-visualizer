// ProviderDetail — focused detail of ONE provider, shown below the selector
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 4).
//
// Pure presenter: takes a provider gadget, an accent and display flags. It:
//   • shows the provider name + icon;
//   • draws a large ring of the provider's TIGHTEST window (not an arbitrary
//     one), labelled "tightest" or the window name;
//   • lists all windows as LimitRows beside/below the ring;
//   • handles empty / loading / error / stale states with text + icons, never
//     colour-only.
//
// Layout adapts by width: ring left + rows right when wide; stacked when narrow
// (breakpoint from UiTokens.popupStackBreakpoint).

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."
import "../UsageUiModel.js" as Model

Item {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    property var provider: null
    property color accent: Kirigami.Theme.highlightColor
    property bool dense: false
    property bool showResets: true
    property bool refreshing: false

    implicitHeight: body.implicitHeight

    // ── Derived ─────────────────────────────────────────────────────────
    readonly property string health: Model.providerHealth(provider, Date.now())
    readonly property var limits: Model.validLimits(provider)
    readonly property var tightest: Model.tightestLimit(provider)
    readonly property real frac: tightest ? Math.max(0, Math.min(1, tightest.remainingPercent / 100)) : 0
    readonly property int pct: tightest ? Model.roundedPercent(tightest.remainingPercent) : -1
    readonly property string sev: tightest ? Model.severity(tightest.remainingPercent) : "normal"
    readonly property color ringColor: sev === "critical" ? uiTokens.negativeColor
                                       : (sev === "attention" ? uiTokens.neutralColor : accent)
    // Stack ring above rows below this width.
    readonly property bool stacked: root.width > 0 && root.width < uiTokens.popupStackBreakpoint

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: uiTokens.spacingMd

        // ── Header: icon + name ──────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: uiTokens.spacingSm

            Kirigami.Icon {
                Layout.preferredWidth: uiTokens.iconSm
                Layout.preferredHeight: uiTokens.iconSm
                source: (root.provider && root.provider.brandIconPath && root.provider.brandIconPath.length > 0)
                        ? root.provider.brandIconPath
                        : "preferences-system-network"
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: root.provider ? root.provider.name : ""
                font.weight: Font.DemiBold
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 1
                elide: Text.ElideRight
            }
        }

        // ── Operational states (no data) ────────────────────────────────
        Item {
            Layout.fillWidth: true
            visible: root.health !== "active" && root.health !== "stale"
            implicitHeight: stateRow.implicitHeight
            RowLayout {
                id: stateRow
                anchors.fill: parent
                spacing: uiTokens.spacingSm
                Kirigami.Icon {
                    Layout.preferredWidth: uiTokens.iconXs; Layout.preferredHeight: uiTokens.iconXs
                    Layout.alignment: Qt.AlignVCenter
                    source: root.health === "error" ? "data-error"
                            : (root.health === "loading" ? "view-refresh" : "dialog-information")
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: {
                        if (root.health === "loading") return i18n("Updating…")
                        if (root.health === "error")
                            return (root.provider && root.provider.statusMessage) || i18n("Couldn't load this provider")
                        if (root.health === "unavailable")
                            return (root.provider && root.provider.statusMessage) || i18n("Not available")
                        return i18n("No data")
                    }
                    color: root.health === "error" ? uiTokens.negativeColor : uiTokens.mutedTextColor
                    wrapMode: Text.WordWrap
                }
                QQC2.BusyIndicator {
                    visible: root.health === "loading"
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 16; Layout.preferredHeight: 16
                    running: visible
                }
            }
        }

        // ── Ring + window rows (data present, incl. stale) ──────────────
        RowLayout {
            Layout.fillWidth: true
            visible: root.limits.length > 0
            spacing: uiTokens.spacingMd

            // Large ring = tightest window.
            Item {
                Layout.preferredWidth: root.dense ? 56 : 72
                Layout.preferredHeight: width
                Layout.alignment: Qt.AlignTop

                Canvas {
                    anchors.fill: parent
                    property real frac: root.frac
                    property color fg: root.ringColor
                    property color track: uiTokens.dividerColor
                    onFracChanged: requestPaint()
                    onFgChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d"); ctx.reset()
                        var cx = width/2, cy = height/2
                        var r = Math.max(3, Math.min(width, height)/2 - 4)
                        var lw = Math.max(4, r * 0.16)
                        ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI*2)
                        ctx.strokeStyle = track; ctx.lineWidth = lw; ctx.stroke()
                        ctx.beginPath(); ctx.arc(cx, cy, r, -Math.PI/2, -Math.PI/2 + Math.PI*2*Math.max(0,Math.min(1,frac)))
                        ctx.strokeStyle = fg; ctx.lineWidth = lw; ctx.lineCap = "round"; ctx.stroke()
                    }
                }
                Column {
                    anchors.centerIn: parent
                    spacing: 0
                    PlasmaComponents.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.pct >= 0 ? (root.pct + "%") : "—"
                        font.pixelSize: Kirigami.Theme.defaultFont.pixelSize
                        font.weight: Font.DemiBold
                        color: uiTokens.textColor
                    }
                    PlasmaComponents.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: i18n("left")
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 2
                        color: uiTokens.mutedTextColor
                    }
                }
            }

            // Window rows. Wrap in a column so stacked layout (below) reuses it.
            ColumnLayout {
                id: rowsCol
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                spacing: uiTokens.spacingSm

                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: root.tightest
                          ? i18nc("label under ring", "Tightest: %1", root.tightest.label)
                          : ""
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                    color: uiTokens.mutedTextColor
                    visible: root.limits.length > 1
                }

                Repeater {
                    model: root.limits
                    delegate: LimitRow {
                        required property var modelData
                        Layout.fillWidth: true
                        limit: modelData
                        brand: root.accent
                        showResets: root.showResets
                        isTightest: root.tightest && modelData.label === root.tightest.label
                    }
                }

                // Stale note kept with the data it qualifies.
                PlasmaComponents.Label {
                    visible: root.health === "stale"
                    Layout.fillWidth: true
                    text: i18n("Data may be outdated")
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                    color: uiTokens.neutralColor
                }
            }
        }
    }

    UiTokens { id: uiTokens }
}
