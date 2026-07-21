import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage

Item {
    id: configPage

    property alias cfg_refresh_interval: intervalCombo.currentValue

    implicitHeight: col.implicitHeight

    // Wrap the column in a ScrollView so all providers + extras stay
    // reachable when the list grows beyond the config dialog viewport.
    ScrollView {
        id: scroll
        anchors.fill: parent
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        contentWidth: availableWidth
        contentHeight: col.implicitHeight

        ColumnLayout {
            id: col
            width: scroll.availableWidth
            spacing: 12

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: true
            type: Kirigami.MessageType.Information
            text: i18n("Enable providers you use. API-key providers need a key; CLI providers need the local CLI installed and signed in. Disabled providers stay out of the panel popup.")
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: true
            type: Kirigami.MessageType.Warning
            text: i18n("Credentials are stored in a config file with restrictive permissions (0600). For maximum security, use a dedicated user account and avoid sharing your home directory.")
        }

        // ── Per-provider enable + credentials ──────────────────────────
        Repeater {
            model: ProviderRegistry.providers
            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    CheckBox {
                        id: enBox
                        text: modelData.name
                        checked: modelData.enabled
                        onToggled: ProviderRegistry.setProviderEnabled(modelData.name, checked)
                    }
                    Label {
                        text: modelData.available
                              ? (modelData.authHint || i18n("Ready"))
                              : (modelData.statusMessage || i18n("Not configured"))
                        opacity: 0.65
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    Rectangle {
                        visible: !modelData.available
                        radius: 3
                        color: Qt.rgba(0.5, 0.5, 0.6, 0.35)
                        implicitHeight: soonLabel.implicitHeight + 2
                        implicitWidth: soonLabel.implicitWidth + 8
                        Label {
                            id: soonLabel
                            anchors.centerIn: parent
                            text: i18n("setup needed")
                            font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 1
                        }
                    }
                }

                // API keys for Z.ai / MiniMax
                TextField {
                    visible: modelData.name === "Z.ai" || modelData.name === "MiniMax"
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    echoMode: TextInput.Password
                    placeholderText: modelData.name === "Z.ai"
                                     ? i18n("Z.ai coding-plan token")
                                     : i18n("MiniMax key (sk-cp-…)")
                    Component.onCompleted: text = ProviderRegistry.apiKey(modelData.name)
                    onEditingFinished: ProviderRegistry.setApiKey(modelData.name, text)
                }

                // OpenCode extras
                TextField {
                    visible: modelData.name === "OpenCode"
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    echoMode: TextInput.Password
                    placeholderText: i18n("Cookie header from opencode.ai (optional)")
                    Component.onCompleted: text = ProviderRegistry.setting("opencode_cookie")
                    onEditingFinished: ProviderRegistry.setSetting("opencode_cookie", text)
                }
                TextField {
                    visible: modelData.name === "OpenCode"
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    placeholderText: i18n("Workspace id wrk_… (optional)")
                    Component.onCompleted: text = ProviderRegistry.setting("opencode_workspace_id")
                    onEditingFinished: ProviderRegistry.setSetting("opencode_workspace_id", text)
                }

                Label {
                    visible: modelData.name === "Codex" || modelData.name === "Claude" || modelData.name === "Antigravity"
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    wrapMode: Text.WordWrap
                    opacity: 0.6
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    text: modelData.name === "Codex"
                          ? i18n("Uses `codex` CLI + ~/.codex/auth.json — no key needed.")
                          : (modelData.name === "Claude"
                             ? i18n("Uses `claude` CLI session — no key needed.")
                             : i18n("Reads local Antigravity language server when the app/`agy` is running."))
                }

                Kirigami.Separator { Layout.fillWidth: true; Layout.topMargin: 4 }
            }
        }

        ComboBox {
            id: intervalCombo
            Layout.fillWidth: true
            textRole: "text"
            valueRole: "value"
            model: [
                { text: i18n("Refresh every 1 minute"),  value: 60 },
                { text: i18n("Refresh every 3 minutes"), value: 180 },
                { text: i18n("Refresh every 5 minutes"), value: 300 },
                { text: i18n("Refresh every 15 minutes"), value: 900 }
            ]
            Component.onCompleted: {
                const cur = plasmoid.configuration.refresh_interval || 60
                const idx = model.findIndex(function (m) { return m.value === cur })
                currentIndex = Math.max(0, idx)
            }
        }

        Button {
            text: i18n("Recheck & refresh")
            icon.name: "view-refresh"
            Layout.fillWidth: true
            onClicked: {
                ProviderRegistry.recheckAll()
                ProviderRegistry.refreshAll()
            }
        }
        }
    }
}
