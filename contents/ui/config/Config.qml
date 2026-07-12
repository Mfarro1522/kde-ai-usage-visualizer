import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.cuotas

Kirigami.FormLayout {
    id: configPage
    wideMode: false

    // Plasma config for refresh interval; API keys go to QSettings via ProviderRegistry
    property alias cfg_refresh_interval: intervalCombo.currentValue

    Component.onCompleted: {
        zaiKeyField.text = ProviderRegistry.apiKey("Z.ai")
        minimaxKeyField.text = ProviderRegistry.apiKey("MiniMax")
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: true
        type: Kirigami.MessageType.Information
        text: i18n("API keys for Z.ai and MiniMax. Stored locally in ~/.config/kde-cuotas/plasmoid.conf")
    }

    TextField {
        id: zaiKeyField
        Kirigami.FormData.label: i18n("Z.ai API key:")
        placeholderText: i18n("Coding-plan token")
        echoMode: TextInput.Password
        Layout.fillWidth: true
        onEditingFinished: {
            ProviderRegistry.setApiKey("Z.ai", text)
            ProviderRegistry.refreshAll()
        }
    }

    TextField {
        id: minimaxKeyField
        Kirigami.FormData.label: i18n("MiniMax API key:")
        placeholderText: i18n("Coding-plan key (sk-cp-...)")
        echoMode: TextInput.Password
        Layout.fillWidth: true
        onEditingFinished: {
            ProviderRegistry.setApiKey("MiniMax", text)
            ProviderRegistry.refreshAll()
        }
    }

    ComboBox {
        id: intervalCombo
        Kirigami.FormData.label: i18n("Refresh interval:")
        Layout.fillWidth: true
        textRole: "text"
        valueRole: "value"
        model: [
            { text: i18n("1 minute"),  value: 60 },
            { text: i18n("3 minutes"), value: 180 },
            { text: i18n("5 minutes"), value: 300 },
            { text: i18n("15 minutes"), value: 900 }
        ]
        Component.onCompleted: {
            const cur = plasmoid.configuration.refresh_interval || 60
            const idx = model.findIndex(function (m) { return m.value === cur })
            currentIndex = Math.max(0, idx)
        }
    }

    Button {
        text: i18n("Save API keys")
        icon.name: "document-save"
        Layout.fillWidth: true
        onClicked: {
            ProviderRegistry.setApiKey("Z.ai", zaiKeyField.text)
            ProviderRegistry.setApiKey("MiniMax", minimaxKeyField.text)
            ProviderRegistry.refreshAll()
        }
    }
}
