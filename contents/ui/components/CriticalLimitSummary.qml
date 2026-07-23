// CriticalLimitSummary — the prominent "which quota is tightest?" card at the
// top of the popup (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 3).
//
// Answers the primary question the user has on opening the popup:
//   "Which limit is closest to running out?"
//
// Shows the global tightest (lowest remainingPercent across all enabled
// providers with valid data): provider, window label, percent left, reset.
// Severity is surfaced with a discreet semantic icon + colour on the meter
// only — text stays readable in every theme.
//
// States:
//   • no data           → empty-state with a configure CTA;
//   • refreshing, cache  → keep showing the value (caller keeps last good);
//   • partial error      → value + a soft "partial" hint;
//   • all errored        → recovery message.
//
// Pure presenter.

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import ".."
import "../UsageUiModel.js" as Model

Item {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    property var enabledProviders: []          // Provider gadgets
    property var accentFor: function(provider, index) { return Kirigami.Theme.highlightColor }
    property bool refreshing: false

    signal configureRequested()
    signal providerSelected(string name)      // click jumps to that provider

    // ── Derived ─────────────────────────────────────────────────────────
    readonly property var winner: Model.globalTightest(enabledProviders)
    readonly property var health: Model.freshness(enabledProviders, Date.now())
    readonly property bool hasData: winner !== null
    readonly property string severityLevel: hasData ? Model.severity(winner.remainingPercent) : "normal"

    implicitHeight: bodyCol.implicitHeight

    // ── Body ────────────────────────────────────────────────────────────
    ColumnLayout {
        id: bodyCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: uiTokens.spacingXs

        // Empty / recovery state.
        Item {
            Layout.fillWidth: true
            visible: !root.hasData
            Layout.preferredHeight: emptyRow.implicitHeight

            RowLayout {
                id: emptyRow
                anchors.fill: parent
                spacing: uiTokens.spacingSm

                Kirigami.Icon {
                    Layout.preferredWidth: uiTokens.iconSm
                    Layout.preferredHeight: uiTokens.iconSm
                    source: root.health.anyError ? "data-error" : "preferences-system-network"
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

        // Tightest-limit card.
        Rectangle {
            id: card
            Layout.fillWidth: true
            visible: root.hasData
            radius: uiTokens.radiusMd
            // Surface wash from text colour adapts to any theme. Severity tints
            // the card subtly so it reads at a glance without colour-only text.
            color: {
                var base = uiTokens.surfaceWash
                if (root.severityLevel === "critical")
                    base = Qt.rgba(uiTokens.negativeColor.r, uiTokens.negativeColor.g, uiTokens.negativeColor.b, 0.14)
                else if (root.severityLevel === "attention")
                    base = Qt.rgba(uiTokens.neutralColor.r, uiTokens.neutralColor.g, uiTokens.negativeColor.b, 0.14)
                return base
            }
            border.width: 1
            border.color: uiTokens.dividerColor
            implicitHeight: cardRow.implicitHeight + uiTokens.padSm * 2

            readonly property color brand: root.winner
                ? root.accentFor(root.winner.provider, _winnerIndex())
                : uiTokens.highlightColor

            function _winnerIndex() {
                var list = root.enabledProviders
                for (var i = 0; i < list.length; ++i)
                    if (list[i] === root.winner.provider) return i
                return 0
            }

            RowLayout {
                id: cardRow
                anchors.fill: parent
                anchors.margins: uiTokens.padSm
                spacing: uiTokens.spacingMd

                // Compact ring of the tightest value.
                Item {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.hasData

                    Canvas {
                        anchors.fill: parent
                        property real frac: root.hasData ? Math.max(0, Math.min(1, root.winner.remainingPercent / 100)) : 0
                        property color fg: root.severityLevel === "critical" ? uiTokens.negativeColor
                                          : (root.severityLevel === "attention" ? uiTokens.neutralColor : card.brand)
                        property color track: uiTokens.dividerColor
                        onFracChanged: requestPaint()
                        onFgChanged: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d"); ctx.reset()
                            var cx = width/2, cy = height/2
                            var r = Math.max(2, Math.min(width, height)/2 - 2)
                            var lw = 4
                            ctx.beginPath(); ctx.arc(cx, cy, r, 0, Math.PI*2)
                            ctx.strokeStyle = track; ctx.lineWidth = lw; ctx.stroke()
                            ctx.beginPath(); ctx.arc(cx, cy, r, -Math.PI/2, -Math.PI/2 + Math.PI*2*Math.max(0,Math.min(1,frac)))
                            ctx.strokeStyle = fg; ctx.lineWidth = lw; ctx.lineCap = "round"; ctx.stroke()
                        }
                    }
                    PlasmaComponents.Label {
                        anchors.centerIn: parent
                        text: root.hasData ? (Model.roundedPercent(root.winner.remainingPercent) + "%") : "—"
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 2
                        font.weight: Font.DemiBold
                        color: uiTokens.textColor
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: root.hasData ? root.winner.provider.name : ""
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        text: root.hasData
                              ? i18nc("limit window — percent left", "%1 — %2% left",
                                      root.winner.limit.label,
                                      Model.roundedPercent(root.winner.remainingPercent))
                              : ""
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        color: uiTokens.mutedTextColor
                        elide: Text.ElideRight
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        visible: root.hasData && root.winner.limit.resetDescription && root.winner.limit.resetDescription.length > 0
                        text: root.hasData ? root.winner.limit.resetDescription : ""
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                        color: uiTokens.mutedTextColor
                        opacity: 0.85
                        elide: Text.ElideRight
                    }
                }

                // Discreet severity glyph + "jump to provider" affordance.
                Kirigami.Icon {
                    Layout.preferredWidth: uiTokens.iconXs
                    Layout.preferredHeight: uiTokens.iconXs
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.severityLevel !== "normal"
                    source: root.severityLevel === "critical" ? "data-warning" : "dialog-warning"
                    color: root.severityLevel === "critical" ? uiTokens.negativeColor : uiTokens.neutralColor
                    PlasmaCore.ToolTipArea {
                        anchors.fill: parent
                        mainText: root.severityLevel === "critical"
                                  ? i18n("Critical")
                                  : i18n("Running low")
                        subText: i18n("This window is closest to its limit.")
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.hasData && root.winner.provider) root.providerSelected(root.winner.provider.name)
            }
        }

        // Partial-sync hint (kept separate from the header subtitle so it sits
        // right under the data it qualifies).
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: root.hasData && root.health.partial
            text: root.health.anyError
                  ? i18nc("some providers failed", "Showing cached data — %1 provider could not be refreshed", "%1 providers could not be refreshed", root.health.errorCount)
                  : i18n("Some providers are still syncing…")
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
            color: uiTokens.mutedTextColor
            wrapMode: Text.WordWrap
        }
    }

    UiTokens { id: uiTokens }
}
