// CredentialEditor — expandible credential editor for a provider row
// (PLAN_REDISENO_UI_KDE.md §7.3 / Fase 6).
//
// Replaces the loss-of-focus auto-save (onEditingFinished) with an explicit
// Save / Cancel draft flow, per the Apply/Cancel spike: enabling a provider is
// an immediate action (the switch), but credentials are committed explicitly
// so an accidental focus change never writes a half-entered secret.
//
// Security (PLAN §7.3):
//   • credentials are never revealed by default (echoMode Password);
//   • a show/hide toggle is local to the editor and never copies to clipboard;
//   • nothing is logged; values are written via ProviderRegistry which uses
//     SecureSettings (0600 file, 0700 dir);
//   • Cancel discards the local draft without persisting.
//
// For OpenCode, cookie + workspace id share one editor.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."

ColumnLayout {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    property string providerName: ""
    // providerType: "apikey" (single token) | "opencode" (cookie+workspace) | "none"
    property string providerType: "apikey"
    property var registry: null    // ProviderRegistry invokables

    spacing: uiTokens.spacingXs

    // Local draft state — only persisted on Save.
    property string _apiKeyDraft: ""
    property string _cookieDraft: ""
    property string _workspaceDraft: ""

    Component.onCompleted: _loadCurrent()

    function _loadCurrent() {
        if (!root.registry) return
        if (root.providerType === "apikey")
            root._apiKeyDraft = root.registry.apiKey(root.providerName)
        else if (root.providerType === "opencode") {
            root._cookieDraft = root.registry.setting("opencode_cookie")
            root._workspaceDraft = root.registry.setting("opencode_workspace_id")
        }
    }

    function _save() {
        if (!root.registry) return
        if (root.providerType === "apikey")
            root.registry.setApiKey(root.providerName, root._apiKeyDraft)
        else if (root.providerType === "opencode") {
            root.registry.setSetting("opencode_cookie", root._cookieDraft)
            root.registry.setSetting("opencode_workspace_id", root._workspaceDraft)
        }
    }

    function _discard() {
        // Re-load the persisted values, throwing away local edits.
        _loadCurrent()
    }

    // ── API key editor ──────────────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: uiTokens.spacingXs
        visible: root.providerType === "apikey"

        PlasmaComponents.TextField {
            id: apiKeyField
            Layout.fillWidth: true
            echoMode: showKeyApi.checked ? TextInput.Normal : TextInput.Password
            text: root._apiKeyDraft
            onTextEdited: root._apiKeyDraft = text
            placeholderText: root.providerName === "Z.ai"
                             ? i18n("Z.ai coding-plan token")
                             : i18n("Key (sk-cp-…)")
            Accessible.name: i18n("API key for %1", root.providerName)
        }
        PlasmaComponents.ToolButton {
            id: showKeyApi
            checkable: true
            icon.name: checked ? "view-visible" : "view-hidden"
            QQC2.ToolTip.text: checked ? i18n("Hide") : i18n("Show")
            QQC2.ToolTip.visible: hovered
            Accessible.name: checked ? i18n("Hide key") : i18n("Show key")
        }
    }

    // ── OpenCode editor (cookie + workspace) ────────────────────────────
    PlasmaComponents.TextField {
        Layout.fillWidth: true
        visible: root.providerType === "opencode"
        echoMode: showKeyOpen.checked ? TextInput.Normal : TextInput.Password
        text: root._cookieDraft
        onTextEdited: root._cookieDraft = text
        placeholderText: i18n("Cookie header from opencode.ai (optional)")
        Accessible.name: i18n("OpenCode cookie")
    }
    PlasmaComponents.TextField {
        Layout.fillWidth: true
        visible: root.providerType === "opencode"
        text: root._workspaceDraft
        onTextEdited: root._workspaceDraft = text
        placeholderText: i18n("Workspace id wrk_… (optional)")
        Accessible.name: i18n("OpenCode workspace id")
    }
    // Shared show/hide for the OpenCode cookie field.
    PlasmaComponents.CheckBox {
        id: showKeyOpen
        visible: root.providerType === "opencode"
        text: i18n("Show")
    }

    // ── Save / Cancel ───────────────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: uiTokens.spacingXs
        Layout.topMargin: 2

        PlasmaComponents.Button {
            text: i18n("Save")
            icon.name: "document-save"
            enabled: root.providerType !== "none"
            onClicked: { root._save(); savedHint.visible = true; savedHintTimer.restart() }
        }
        PlasmaComponents.Button {
            text: i18n("Cancel")
            onClicked: root._discard()
        }
        Item { Layout.fillWidth: true }
        PlasmaComponents.Label {
            id: savedHint
            visible: false
            text: i18n("Saved")
            color: uiTokens.positiveColor
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
        }
        Timer {
            id: savedHintTimer
            interval: 2000
            onTriggered: savedHint.visible = false
        }
    }

    UiTokens { id: uiTokens }
}
