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

    readonly property var cfg: Plasmoid.configuration
    readonly property string compactStyle: cfg.compact_style || "bar"
    readonly property string expandedStyle: cfg.expanded_style || "cards"
    readonly property bool useBrand: cfg.use_brand_colors !== false

    preferredRepresentation: compactRepresentation

    Component.onCompleted: {
        const list = ProviderRegistry.enabledProviders
        if (list.length > 0)
            selectedProvider = list[0].name
        else if (ProviderRegistry.providers.length > 0)
            selectedProvider = ProviderRegistry.providers[0].name
    }

    Timer {
        interval: Math.max(15, cfg.refresh_interval || 60) * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: ProviderRegistry.refreshAll()
    }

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

    // ── Panel compact ────────────────────────────────────────────────
    compactRepresentation: Item {
        id: compact
        Layout.preferredWidth: Math.max(40, cfg.compact_width || 120)
        Layout.preferredHeight: {
            if (root.compactStyle === "circle")
                return Math.max(22, (cfg.compact_circle_size || 18) + 6)
            return 28
        }

        readonly property var provider: ProviderRegistry.providerByName(root.selectedProvider)
        readonly property var firstLimit: (provider && provider.limits.length > 0) ? provider.limits[0] : null
        readonly property real frac: firstLimit ? firstLimit.remainingPercent / 100 : 0
        readonly property color brand: (root.useBrand && provider) ? provider.accentColor : Kirigami.Theme.highlightColor
        readonly property string pctText: firstLimit ? (Math.round(firstLimit.remainingPercent) + "%") : "—"

        RowLayout {
            anchors.fill: parent
            anchors.margins: 2
            spacing: 6

            Kirigami.Icon {
                visible: cfg.compact_show_icon !== false
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                source: (compact.provider && compact.provider.brandIconPath)
                        ? compact.provider.brandIconPath
                        : "preferences-system-network"
                active: mouseArea.containsMouse
            }

            PlasmaComponents.Label {
                visible: !!cfg.compact_show_name
                text: compact.provider ? compact.provider.name : ""
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                color: compact.brand
                elide: Text.ElideRight
                Layout.maximumWidth: 56
            }

            UsageMeter {
                id: compactMeter
                Layout.fillWidth: root.compactStyle === "bar"
                                  || root.compactStyle === "blocks"
                                  || root.compactStyle === "hash"
                                  || root.compactStyle === "dots"
                                  || root.compactStyle === "braille"
                                  || root.compactStyle === "ascii"
                Layout.preferredWidth: root.compactStyle === "circle"
                                       ? (cfg.compact_circle_size || 18)
                                       : implicitWidth
                Layout.preferredHeight: implicitHeight
                fraction: compact.frac
                accent: compact.brand
                style: root.compactStyle
                barHeight: cfg.compact_bar_height || 6
                circleSize: cfg.compact_circle_size || 18
                asciiCells: cfg.ascii_width || 8
            }

            PlasmaComponents.Label {
                visible: cfg.compact_show_percent !== false
                         && root.compactStyle !== "text"
                         && root.compactStyle !== "minimal"
                text: compact.pctText
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                font.weight: Font.DemiBold
                color: compact.brand
            }
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.MiddleButton)
                    ProviderRegistry.refreshAll()
                else
                    root.expanded = !root.expanded
            }
        }

        PlasmaCore.ToolTipArea {
            anchors.fill: parent
            mainText: compact.provider ? compact.provider.name : i18n("PlanFuel")
            subText: {
                if (!compact.provider) return i18n("No provider")
                if (compact.firstLimit)
                    return Math.round(compact.firstLimit.remainingPercent) + i18n("% left")
                            + (compact.firstLimit.resetDescription ? "\n" + compact.firstLimit.resetDescription : "")
                return compact.provider.statusMessage || i18n("No data")
            }
        }
    }

    // ── Popup expanded ───────────────────────────────────────────────
    fullRepresentation: Item {
        id: expandedView
        Layout.preferredWidth: Math.max(280, cfg.expanded_width || 380)
        Layout.preferredHeight: contentColumn.implicitHeight + 32

        readonly property bool dense: !!cfg.expanded_dense
        readonly property string layoutStyle: (root.expandedStyle || "cards").toLowerCase()
        readonly property bool showCards: layoutStyle === "cards"
                                         || layoutStyle === "dense"
                                         || layoutStyle === "list"
                                         || layoutStyle === ""
        readonly property bool showCircles: layoutStyle === "circles"
        readonly property bool showAscii: layoutStyle === "ascii"

        Rectangle {
            anchors.fill: parent
            color: Kirigami.Theme.backgroundColor
            border.color: cfg.show_border !== false
                          ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.15)
                          : "transparent"
            border.width: 1
            radius: cfg.card_radius || 10
            opacity: 0.97
        }

        ColumnLayout {
            id: contentColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: expandedView.dense ? 10 : 16
            spacing: expandedView.dense ? 6 : 12

            PlasmaComponents.Label {
                visible: cfg.expanded_show_header !== false
                text: i18n("PlanFuel")
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 2
                font.weight: Font.DemiBold
            }

            // cards (default) / dense — empty model when hidden so nothing stacks
            Repeater {
                model: expandedView.showCards ? ProviderRegistry.enabledProviders : []
                delegate: ProviderCard {
                    required property var modelData
                    Layout.fillWidth: true
                    provider: modelData
                    isSelected: modelData && modelData.name === root.selectedProvider
                    dense: expandedView.dense || expandedView.layoutStyle === "dense" || expandedView.layoutStyle === "list"
                    onSwitchTo: {
                        if (modelData)
                            root.selectedProvider = modelData.name
                    }
                }
            }

            // grid of circles
            Flow {
                Layout.fillWidth: true
                spacing: 12
                visible: expandedView.showCircles
                height: expandedView.showCircles ? implicitHeight : 0
                Repeater {
                    model: expandedView.showCircles ? ProviderRegistry.enabledProviders : []
                    delegate: Item {
                        required property var modelData
                        width: 96
                        height: 110
                        readonly property var lim: (modelData && modelData.limits && modelData.limits.length)
                                                   ? modelData.limits[0] : null
                        readonly property color brand: (root.useBrand && modelData) ? modelData.accentColor : Kirigami.Theme.highlightColor

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            CircleMeter {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 56
                                height: 56
                                lineWidth: 5
                                fraction: lim ? lim.remainingPercent / 100 : 0
                                accent: brand
                                showPercent: true
                            }
                            PlasmaComponents.Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData ? modelData.name : ""
                                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                                color: brand
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: if (modelData) root.selectedProvider = modelData.name
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: 8
                            color: "transparent"
                            border.width: modelData && modelData.name === root.selectedProvider ? 2 : 0
                            border.color: brand
                        }
                    }
                }
            }

            // pure ascii dashboard
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: expandedView.showAscii
                Repeater {
                    model: expandedView.showAscii ? ProviderRegistry.enabledProviders : []
                    delegate: PlasmaComponents.Label {
                        required property var modelData
                        Layout.fillWidth: true
                        font.family: "monospace"
                        font.pixelSize: 12
                        color: (root.useBrand && modelData) ? modelData.accentColor : Kirigami.Theme.textColor
                        text: {
                            if (!modelData) return ""
                            const lim = (modelData.limits && modelData.limits.length) ? modelData.limits[0] : null
                            const pct = lim ? Math.round(lim.remainingPercent) : -1
                            const cells = cfg.ascii_width || 10
                            const f = pct < 0 ? 0 : Math.round(cells * pct / 100)
                            let bar = "["
                            for (let i = 0; i < cells; ++i) bar += (i < f) ? "█" : "░"
                            bar += "]"
                            const name = (modelData.name + "          ").slice(0, 12)
                            const p = pct < 0 ? "  —" : ((pct < 10 ? "  " : (pct < 100 ? " " : "")) + pct + "%")
                            return name + " " + bar + p
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: if (modelData) root.selectedProvider = modelData.name
                        }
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
                Layout.topMargin: 4
                spacing: 8
                visible: cfg.expanded_show_footer !== false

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
