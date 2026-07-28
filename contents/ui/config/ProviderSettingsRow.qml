// ProviderSettingsRow — a scannable provider row for the Providers page
// (PLAN_REDISENO_UI_KDE.md §7.3 / Fase 6).
//
// Replaces the long checkbox/textfield sequence with a one-line row:
//   icon/monogram · name · auth chip · status · Edit (when applicable) · switch
// The Edit action expands a CredentialEditor in place. Brand colour is limited
// to the icon; text stays in the theme colour for readability.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import ".."
import "../UsageUiModel.js" as Model

ColumnLayout {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    required property var provider
    property var registry: null
    // credentialType: "apikey" | "opencode" | "none" (CLI/local auth, no field)
    readonly property string credentialType: _resolveCredType()
    // Auth-method label for the chip.
    readonly property string authMethod: _resolveAuthMethod()
    readonly property color brand: provider ? provider.accentColor : Kirigami.Theme.highlightColor
    readonly property string health: Model.providerHealth(provider, Date.now())
    property string logoTheme: "auto"
    readonly property string logoSource: Model.providerLogo(
        provider, logoTheme, Kirigami.Theme.backgroundColor)

    function _resolveCredType() {
        if (!provider) return "none"
        if (provider.name === "Z.ai" || provider.name === "MiniMax") return "apikey"
        if (provider.name === "OpenCode") return "opencode"
        return "none"
    }
    function _resolveAuthMethod() {
        if (!provider) return ""
        if (credentialType === "apikey") return i18n("API key")
        if (credentialType === "opencode") return i18n("Local service")
        if (provider.name === "Codex") return i18n("Local CLI")
        if (provider.name === "Claude") return i18n("Local CLI")
        if (provider.name === "Antigravity") return i18n("Local service")
        return i18n("Local")
    }

    Layout.fillWidth: true
    spacing: 0

    // ── The row ─────────────────────────────────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        radius: uiTokens.radiusMd
        color: uiTokens.surfaceWash
        border.width: 1
        border.color: uiTokens.dividerColor
        implicitHeight: rowLayout.implicitHeight + uiTokens.padSm * 2

        RowLayout {
            id: rowLayout
            anchors.fill: parent
            anchors.margins: uiTokens.padSm
            spacing: uiTokens.spacingSm

            // Identity icon / monogram (brand-coloured).
            Item {
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                Layout.alignment: Qt.AlignVCenter
                Kirigami.Icon {
                    anchors.fill: parent
                    visible: root.logoSource.length > 0
                    source: root.logoSource
                }
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    visible: root.logoSource.length === 0
                    color: root.brand
                    PlasmaComponents.Label {
                        anchors.centerIn: parent
                        text: root.provider ? root.provider.name.charAt(0) : "?"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }
            }

            // Name + status column.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: root.provider ? root.provider.name : ""
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: {
                        if (!root.provider) return ""
                        if (!root.provider.available)
                            return root.provider.statusMessage || i18n("Setup needed")
                        return root.provider.statusMessage || i18n("Ready")
                    }
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: !root.provider || !root.provider.available
                           ? uiTokens.neutralColor : uiTokens.mutedTextColor
                    elide: Text.ElideRight
                }
            }

            // Auth-method chip.
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                radius: uiTokens.radiusPill
                color: Qt.rgba(root.brand.r, root.brand.g, root.brand.b, 0.16)
                implicitHeight: authChip.implicitHeight + 4
                implicitWidth: authChip.implicitWidth + 10
                PlasmaComponents.Label {
                    id: authChip
                    anchors.centerIn: parent
                    text: root.authMethod
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                    color: uiTokens.textColor
                }
            }

            // Edit button (only when there are credentials to edit).
            PlasmaComponents.Button {
                visible: root.credentialType !== "none"
                text: editor.expanded ? i18n("Close") : i18n("Edit")
                icon.name: editor.expanded ? "document-close" : "document-edit"
                flat: true
                onClicked: editor.expanded = !editor.expanded
            }

            // Enable switch (immediate action, per Apply/Cancel spike). The
            // shell still offers Apply/Cancel for appearance; enable toggles
            // are intentionally immediate and reversible here.
            PlasmaComponents.Switch {
                checked: root.provider && root.provider.enabled
                onToggled: if (root.registry) root.registry.setProviderEnabled(root.provider.name, checked)
                QQC2.ToolTip.text: i18n("Show or hide this provider in the panel")
                QQC2.ToolTip.visible: hovered
                Accessible.name: i18n("Enable %1", root.provider ? root.provider.name : "")
            }
        }
    }

    // ── Expandable credential editor ────────────────────────────────────
    ColumnLayout {
        id: editor
        property bool expanded: false
        Layout.fillWidth: true
        Layout.leftMargin: uiTokens.padSm
        Layout.rightMargin: uiTokens.padSm
        Layout.topMargin: uiTokens.spacingXs
        visible: expanded
        spacing: uiTokens.spacingXs

        CredentialEditor {
            Layout.fillWidth: true
            visible: editor.expanded && root.credentialType !== "none"
            providerName: root.provider ? root.provider.name : ""
            providerType: root.credentialType
            registry: root.registry
        }

        // Setup hint for CLI providers (no credential field).
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: editor.expanded && root.credentialType === "none" && root.provider
            wrapMode: Text.WordWrap
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: uiTokens.mutedTextColor
            text: {
                if (!root.provider) return ""
                if (root.provider.name === "Codex")
                    return i18n("Uses the `codex` CLI and ~/.codex/auth.json — sign in with `codex login`.")
                if (root.provider.name === "Claude")
                    return i18n("Uses the `claude` CLI session — sign in with the CLI.")
                if (root.provider.name === "Antigravity")
                    return i18n("Reads the local Antigravity language server when the app or `agy` is running.")
                return i18n("No credentials required for this provider.")
            }
        }
    }

    UiTokens { id: uiTokens }
}
