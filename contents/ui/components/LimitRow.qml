// LimitRow — a single usage window row in the provider detail
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 4).
//
// Shows: window label, percent left, a progress bar, and the reset description
// as secondary text. Brand colour fills the bar (a signal), text stays in the
// theme colour. Severity is conveyed by the bar fill only when it crosses a
// threshold, never by recolouring the text.

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."
import "../UsageUiModel.js" as Model

Item {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    property var limit: null                // UsageLimit gadget
    property color brand: Kirigami.Theme.highlightColor
    property bool showResets: true
    property bool isTightest: false

    implicitHeight: col.implicitHeight

    // ── Derived ─────────────────────────────────────────────────────────
    readonly property real frac: limit ? Math.max(0, Math.min(1, limit.remainingPercent / 100)) : 0
    readonly property int pct: limit ? Model.roundedPercent(limit.remainingPercent) : -1
    readonly property string sev: limit ? Model.severity(limit.remainingPercent) : "normal"
    readonly property color fill: sev === "critical" ? uiTokens.negativeColor
                                  : (sev === "attention" ? uiTokens.neutralColor : brand)

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: uiTokens.spacingXs

        RowLayout {
            Layout.fillWidth: true
            spacing: uiTokens.spacingXs

            // Tightest marker — discreet dot, not a coloured chip.
            Rectangle {
                visible: root.isTightest
                Layout.preferredWidth: 6; Layout.preferredHeight: 6
                radius: 3
                Layout.alignment: Qt.AlignVCenter
                color: root.fill
            }

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: root.limit ? root.limit.label : ""
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                color: uiTokens.textColor
                elide: Text.ElideRight
            }
            PlasmaComponents.Label {
                text: root.pct >= 0 ? i18n("%1% left", root.pct) : "—"
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                font.weight: Font.DemiBold
                color: uiTokens.textColor
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            radius: height / 2
            color: uiTokens.dividerColor
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * root.frac
                radius: parent.radius
                color: root.fill
                Behavior on width { NumberAnimation { duration: uiTokens.durProgress; easing.type: Easing.OutCubic } }
            }
        }

        PlasmaComponents.Label {
            visible: root.showResets && root.limit && root.limit.resetDescription && root.limit.resetDescription.length > 0
            Layout.fillWidth: true
            text: root.limit ? root.limit.resetDescription : ""
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
            color: uiTokens.mutedTextColor
            opacity: 0.9
            elide: Text.ElideRight
        }
    }

    Accessible.name: limit ? (limit.label + ": " + (pct >= 0 ? pct + "%" : "")) : ""

    UiTokens { id: uiTokens }
}
