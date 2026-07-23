// StatusMessage — a compact, contextual status line for the popup
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 5).
//
// Used for recovery / partial-failure hints that need to sit near the data
// they qualify. Severity picks an icon and (subtly) a text colour, but the
// message text always carries the meaning — colour is never the only signal.
// It is NOT a substitute for the global header subtitle; it surfaces
// per-section or per-action context.

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."

Item {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    // type ∈ "info" | "warning" | "error"
    property string type: "info"
    property string message: ""
    property string actionLabel: ""
    signal actionTriggered()

    readonly property bool visible_: message.length > 0
    implicitHeight: visible_ ? row.implicitHeight : 0
    visible: visible_

    readonly property color accentColor: type === "error" ? uiTokens.negativeColor
                                          : (type === "warning" ? uiTokens.neutralColor : uiTokens.mutedTextColor)
    readonly property string iconName: type === "error" ? "data-error"
                                       : (type === "warning" ? "dialog-warning" : "dialog-information")

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: uiTokens.spacingXs

        Kirigami.Icon {
            Layout.preferredWidth: uiTokens.iconXs
            Layout.preferredHeight: uiTokens.iconXs
            Layout.alignment: Qt.AlignVCenter
            source: root.iconName
            color: root.accentColor
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: root.message
            color: uiTokens.textColor
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
        PlasmaComponents.Button {
            // Flat text-button styled to read like a link action.
            visible: root.actionLabel.length > 0
            text: root.actionLabel
            flat: true
            onClicked: root.actionTriggered()
        }
    }

    Accessible.role: Accessible.StaticText
    Accessible.name: message

    UiTokens { id: uiTokens }
}
