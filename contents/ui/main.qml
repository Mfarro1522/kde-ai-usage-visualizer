import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.cuotas

PlasmoidItem {
    id: root

    property string selectedProvider: ""

    preferredRepresentation: compactRepresentation

    // Prefer first enabled provider once registry is ready
    Component.onCompleted: {
        const list = ProviderRegistry.enabledProviders
        if (list.length > 0)
            selectedProvider = list[0].name
        else if (ProviderRegistry.providers.length > 0)
            selectedProvider = ProviderRegistry.providers[0].name
    }

    // Re-read enable flags from disk often enough that Settings toggles apply
    // (config UI runs in another process and only writes QSettings).
    Timer {
        interval: Math.max(15, Plasmoid.configuration.refresh_interval || 60) * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: ProviderRegistry.refreshAll()
    }

    // Poll enable flags written by Settings (other process) without heavy probes
    Timer {
        interval: 1500
        running: true
        repeat: true
        onTriggered: ProviderRegistry.syncEnabledFromSettings()
    }

    onExpandedChanged: {
        if (expanded) {
            ProviderRegistry.recheckAll()
            ProviderRegistry.refreshAll()
        }
    }

    compactRepresentation: Item {
        id: compact
        Layout.preferredWidth: 110
        Layout.preferredHeight: 28

        readonly property var provider: ProviderRegistry.providerByName(root.selectedProvider)
        readonly property var firstLimit: (provider && provider.limits.length > 0) ? provider.limits[0] : null

        RowLayout {
            anchors.fill: parent
            spacing: 6

            Kirigami.Icon {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                source: (compact.provider && compact.provider.brandIconPath) ? compact.provider.brandIconPath : "preferences-system-network"
                active: mouseArea.containsMouse
            }

            CapsuleBar {
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                fraction: (compact.firstLimit) ? compact.firstLimit.remainingPercent / 100 : 0
                accent: compact.provider ? compact.provider.accentColor : "#7A69DB"
            }

            PlasmaComponents.Label {
                text: (compact.firstLimit)
                      ? Math.round(compact.firstLimit.remainingPercent) + "%"
                      : "—"
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                font.weight: Font.DemiBold
                color: compact.provider ? compact.provider.accentColor : Kirigami.Theme.textColor
            }
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: Item {
        id: expandedView
        Layout.preferredWidth: 380
        Layout.preferredHeight: contentColumn.implicitHeight + 32

        Rectangle {
            anchors.fill: parent
            color: Kirigami.Theme.backgroundColor
            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.15)
            border.width: 1
            radius: 10
            opacity: 0.97
        }

        ColumnLayout {
            id: contentColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 12

            PlasmaComponents.Label {
                text: i18n("PlanFuel")
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 2
                font.weight: Font.DemiBold
            }

            // Only enabled providers in the popup
            Repeater {
                model: ProviderRegistry.enabledProviders
                delegate: ProviderCard {
                    required property var modelData
                    Layout.fillWidth: true
                    provider: modelData
                    isSelected: modelData && modelData.name === root.selectedProvider
                    onSwitchTo: {
                        if (modelData)
                            root.selectedProvider = modelData.name
                    }
                }
            }

            PlasmaComponents.Label {
                visible: ProviderRegistry.enabledProviders.length === 0
                text: i18n("No providers enabled. Open Settings to turn some on.")
                wrapMode: Text.WordWrap
                opacity: 0.7
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 8
                spacing: 8

                PlasmaComponents.Button {
                    text: i18n("Refresh")
                    icon.name: "view-refresh"
                    onClicked: ProviderRegistry.refreshAll()
                }

                Item { Layout.fillWidth: true }

                PlasmaComponents.Button {
                    text: i18n("Settings…")
                    onClicked: {
                        const action = Plasmoid.internalAction("configure")
                        if (action)
                            action.trigger()
                    }
                }
            }
        }
    }
}
