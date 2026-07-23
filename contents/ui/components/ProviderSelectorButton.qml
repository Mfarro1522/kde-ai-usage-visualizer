// ProviderSelectorButton — one tab in the popup's provider selector
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 4).
//
// Accessible by keyboard (it is a real AbstractButton, not a MouseArea), with
// selection from the theme highlight colour and brand colour limited to the
// icon/dot so identity reads without flooding text. Compact footprint so the
// selector scales to ~6 providers before scrolling.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."
import "../UsageUiModel.js" as Model

QQC2.AbstractButton {
    id: btn

    // ── Inputs ──────────────────────────────────────────────────────────
    property var provider: null
    property color brand: Kirigami.Theme.highlightColor
    property bool selected: false

    // ── Derived ─────────────────────────────────────────────────────────
    readonly property string health: Model.providerHealth(provider, Date.now())
    readonly property var tightest: provider ? Model.tightestLimit(provider) : null
    readonly property int pct: tightest ? Model.roundedPercent(tightest.remainingPercent) : -1
    readonly property bool showPct: pct >= 0 && health !== "loading"

    implicitWidth: row.implicitWidth + uiTokens.padSm * 2
    implicitHeight: row.implicitHeight + uiTokens.spacingXs * 2
    padding: 0
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    checkable: false

    background: Rectangle {
        radius: uiTokens.radiusPill
        // Selection colour comes from the theme; brand only tints subtly.
        color: btn.selected
               ? Qt.rgba(uiTokens.highlightColor.r, uiTokens.highlightColor.g, uiTokens.highlightColor.b, 0.22)
               : (btn.hovered ? uiTokens.surfaceWash : "transparent")
        border.width: btn.selected ? 1 : 0
        border.color: Qt.rgba(uiTokens.highlightColor.r, uiTokens.highlightColor.g, uiTokens.highlightColor.b, 0.6)
        // Focus ring for keyboard nav (PLAN §6.6).
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.width: btn.activeFocus ? 1 : 0
            border.color: uiTokens.highlightColor
        }
    }

    contentItem: RowLayout {
        id: row
        spacing: uiTokens.spacingXs

        // Brand identity: icon if available, else a brand-coloured dot with the
        // initial. Brand stays a signal, never the text colour.
        Item {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter
            Kirigami.Icon {
                anchors.fill: parent
                visible: btn.provider && btn.provider.brandIconPath && btn.provider.brandIconPath.length > 0
                source: btn.provider ? btn.provider.brandIconPath : ""
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                visible: !(btn.provider && btn.provider.brandIconPath && btn.provider.brandIconPath.length > 0)
                color: btn.brand
                PlasmaComponents.Label {
                    anchors.centerIn: parent
                    text: btn.provider ? btn.provider.name.charAt(0) : "?"
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    color: uiTokens.textColor
                }
            }
        }

        PlasmaComponents.Label {
            Layout.alignment: Qt.AlignVCenter
            text: btn.provider ? btn.provider.name : ""
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.weight: btn.selected ? Font.DemiBold : Font.Normal
            color: uiTokens.textColor
            elide: Text.ElideRight
            Layout.maximumWidth: 90
        }

        // Tightest percent badge (theme text colour; severity dot beside it).
        PlasmaComponents.Label {
            visible: btn.showPct
            Layout.alignment: Qt.AlignVCenter
            text: btn.pct + "%"
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
            font.weight: Font.DemiBold
            color: uiTokens.mutedTextColor
        }
        Rectangle {
            visible: btn.showPct
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 6; Layout.preferredHeight: 6
            radius: 3
            color: {
                var sev = Model.severity(btn.tightest.remainingPercent)
                return sev === "critical" ? uiTokens.negativeColor
                       : sev === "attention" ? uiTokens.neutralColor
                       : btn.brand
            }
        }

        // Loading spinner instead of a number.
        QQC2.BusyIndicator {
            visible: btn.health === "loading"
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 12; Layout.preferredHeight: 12
            running: visible
        }
    }

    Accessible.name: provider ? provider.name : ""
    Accessible.description: {
        if (!provider) return ""
        if (health === "loading") return i18n("Updating")
        if (pct >= 0) return i18n("%1% left", pct)
        return provider.statusMessage || i18n("No data")
    }
    Accessible.role: Accessible.PageTab // selectable tab in a tablist

    UiTokens { id: uiTokens }
}
