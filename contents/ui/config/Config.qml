// Config — the Providers settings page (PLAN_REDISENO_UI_KDE.md §7.3 / Fase 6).
//
// Redesigned from a long checkbox/textfield form into scannable provider rows
// with explicit credential editing. Lives inside the native Plasma config
// dialog: we do NOT recreate the sidebar or the Apply/Cancel footer.
//
// Apply/Cancel semantics (spike outcome):
//   • enabling/disabling a provider is an immediate action (the switch) and is
//     reversible in-place — documented in the inline note;
//   • credentials are committed explicitly via Save/Cancel in the editor, never
//     on focus loss, so a half-entered secret is never written;
//   • secrets stay in SecureSettings (0600); nothing moves to the ordinary
//     plasmoid config just to gain Apply semantics.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage

Item {
    id: configPage

    property alias cfg_refresh_interval: intervalCombo.currentValue
    property string cfg_logo_theme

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

            // ── Page header ───────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label {
                    text: i18n("Providers")
                    font.weight: Font.DemiBold
                    font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 2
                }
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.disabledTextColor
                    text: i18n("Enable the providers you use. API-key providers need a key; CLI providers need the local CLI installed and signed in. Disabled providers are hidden from the panel.")
                }
            }

            // ── Compact, expandable security notice ───────────────────────
            // Collapsed by default so it stops competing with the intro text;
            // expands for the full guidance.
            ColumnLayout {
                id: securityNotice
                Layout.fillWidth: true
                spacing: 0
                property bool expanded: false
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Kirigami.Icon {
                        Layout.preferredWidth: 16; Layout.preferredHeight: 16
                        source: "security-high"
                    }
                    Label {
                        Layout.fillWidth: true
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        text: Qt.platform.os === "windows"
                              ? i18n("Credentials are encrypted for your Windows account (DPAPI).")
                              : i18n("Credentials are stored with restrictive permissions (0600).")
                        color: Kirigami.Theme.disabledTextColor
                        wrapMode: Text.WordWrap
                    }
                    Button {
                        flat: true
                        text: securityNotice.expanded ? i18n("Less") : i18n("More")
                        onClicked: securityNotice.expanded = !securityNotice.expanded
                    }
                }
                Label {
                    Layout.fillWidth: true
                    visible: securityNotice.expanded
                    wrapMode: Text.WordWrap
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    color: Kirigami.Theme.disabledTextColor
                    text: i18n("For maximum security, use a dedicated user account and avoid sharing your home directory. Enabling a provider applies immediately; credentials are saved only when you press Save in their editor.")
                }
            }

            // ── Provider rows ─────────────────────────────────────────────
            Repeater {
                model: ProviderRegistry.providers
                delegate: ProviderSettingsRow {
                    required property var modelData
                    Layout.fillWidth: true
                    provider: modelData
                    registry: ProviderRegistry
                    logoTheme: configPage.cfg_logo_theme || "auto"
                }
            }

            // ── Refresh interval ──────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label {
                    text: i18n("Update interval")
                    Layout.alignment: Qt.AlignVCenter
                }
                ComboBox {
                    id: intervalCombo
                    Layout.fillWidth: true
                    textRole: "text"
                    valueRole: "value"
                    model: [
                        { text: i18n("Every 1 minute"),  value: 60 },
                        { text: i18n("Every 3 minutes"), value: 180 },
                        { text: i18n("Every 5 minutes"), value: 300 },
                        { text: i18n("Every 15 minutes"), value: 900 }
                    ]
                    Component.onCompleted: {
                        const cur = plasmoid.configuration.refresh_interval || 60
                        const idx = model.findIndex(function (m) { return m.value === cur })
                        currentIndex = Math.max(0, idx)
                    }
                }
            }

            // ── Secondary action: re-detect / refresh ─────────────────────
            Button {
                text: i18n("Re-detect & refresh")
                icon.name: "view-refresh"
                Layout.fillWidth: true
                onClicked: {
                    ProviderRegistry.recheckAll()
                    ProviderRegistry.refreshAll()
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            UpdateRow { Layout.fillWidth: true }
        }
    }
}
