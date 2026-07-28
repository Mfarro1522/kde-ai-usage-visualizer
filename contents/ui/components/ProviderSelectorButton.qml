// ProviderSelectorButton — one tab in the popup's provider selector
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 4).
//
// Accessible by keyboard (it is a real AbstractButton, not a MouseArea).
// The selector is deliberately icon-only: the focused detail immediately
// below already shows the provider name and quota, so repeating those values
// in every tab only adds visual noise.

import QtQuick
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
    property string logoTheme: "auto"
    readonly property string logoSource: Model.providerLogo(
        provider, logoTheme, Kirigami.Theme.backgroundColor)

    // ── Derived ─────────────────────────────────────────────────────────
    readonly property string health: Model.providerHealth(provider, Date.now())
    readonly property var tightest: provider ? Model.tightestLimit(provider) : null
    readonly property int pct: tightest ? Model.roundedPercent(tightest.remainingPercent) : -1
    implicitWidth: 34
    implicitHeight: 32
    padding: 0
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    checkable: false

    background: Rectangle {
        radius: uiTokens.radiusSm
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

    contentItem: Item {
        Item {
            width: 20
            height: 20
            anchors.centerIn: parent
            opacity: btn.selected ? 1.0 : (btn.hovered ? 0.78 : 0.42)

            Kirigami.Icon {
                anchors.fill: parent
                visible: btn.logoSource.length > 0
                source: btn.logoSource
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                visible: btn.logoSource.length === 0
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
    }

    Accessible.name: provider ? provider.name : ""
    Accessible.description: {
        if (!provider) return ""
        if (health === "loading") return i18n("Updating")
        if (pct >= 0) return i18n("%1% left", pct)
        return provider.statusMessage || i18n("No data")
    }
    Accessible.role: Accessible.PageTab // selectable tab in a tablist

    QQC2.ToolTip.text: {
        if (!provider) return ""
        if (health === "loading") return i18n("%1 · Updating…", provider.name)
        if (pct >= 0) return i18n("%1 · %2% left", provider.name, pct)
        return provider.name
    }
    QQC2.ToolTip.visible: hovered
    QQC2.ToolTip.delay: 500

    UiTokens { id: uiTokens }
}
