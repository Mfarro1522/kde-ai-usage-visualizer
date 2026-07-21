import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage
import "colorThemes.js" as Themes

PlasmoidItem {
    id: root

    property string selectedProvider: ""

    readonly property var cfg: Plasmoid.configuration
    readonly property string compactStyle: (cfg.compact_style || "bar").toLowerCase()
    readonly property string expandedStyle: (cfg.expanded_style || "cards").toLowerCase()
    readonly property string colorMode: (cfg.color_mode || (cfg.use_brand_colors === false ? "palette" : "brand")).toLowerCase()

    preferredRepresentation: compactRepresentation

    /// Resolve accent for a provider. index = position among enabled providers.
    function accentFor(provider, index) {
        if (!provider)
            return Kirigami.Theme.highlightColor
        const mode = colorMode
        if (mode === "theme")
            return Kirigami.Theme.highlightColor
        if (mode === "palette")
            return Themes.colorAt(cfg.palette_family || "pastel", cfg.palette_variant || 0, index || 0)
        // brand (default)
        return provider.accentColor || Kirigami.Theme.highlightColor
    }

    function enabledIndexOf(name) {
        const list = ProviderRegistry.enabledProviders
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].name === name)
                return i
        }
        return 0
    }

    // ── Auto size helpers (used when style changes; manual sliders override via cfg) ──
    function compactContentWidth() {
        const style = compactStyle
        const pad = 8
        const gap = 6
        let w = pad
        if (cfg.compact_show_icon !== false)
            w += 16 + gap
        if (cfg.compact_show_name)
            w += 52 + gap

        if (style === "circle")
            w += (cfg.compact_circle_size || 18)
        else if (style === "text")
            w += 58
        else if (style === "minimal")
            w += 26
        else if (style === "blocks" || style === "ascii" || style === "hash"
                 || style === "dots" || style === "braille")
            w += Math.max(48, ((cfg.ascii_width || 8) + 2) * 8)
        else
            // bar: use configured width as total target
            return Math.max(56, cfg.compact_width || 120)

        if (cfg.compact_show_percent !== false && style !== "text" && style !== "minimal")
            w += gap + 30
        return Math.ceil(w + pad)
    }

    function expandedContentWidth() {
        const style = expandedStyle
        const n = Math.max(1, ProviderRegistry.enabledProviders.length)
        if (style === "ascii")
            return Math.max(240, 140 + ((cfg.ascii_width || 10) + 2) * 9)
        if (style === "circles")
            return Math.max(220, Math.min(520, n * 104 + 32))
        if (style === "list" || style === "dense")
            return Math.max(300, Math.min(420, cfg.expanded_width || 340))
        return Math.max(320, cfg.expanded_width || 380)
    }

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

    // The registry watches plasmoid.conf via QFileSystemWatcher and emits
    // settingsChangedExternally() when the Settings dialog (a separate
    // process) writes new enable flags or credentials. We react instantly
    // instead of polling every 1.5s.
    Connections {
        target: ProviderRegistry
        function onSettingsChangedExternally() {
            ProviderRegistry.refreshAll()
        }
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

        // Fit content for circle/text/ascii; bar uses slider width
        Layout.preferredWidth: root.compactContentWidth()
        Layout.minimumWidth: Layout.preferredWidth
        Layout.maximumWidth: root.compactStyle === "bar"
                             ? Math.max(Layout.preferredWidth, cfg.compact_width || 120)
                             : Layout.preferredWidth
        Layout.preferredHeight: {
            if (root.compactStyle === "circle")
                return Math.max(22, (cfg.compact_circle_size || 18) + 4)
            return 26
        }
        Layout.minimumHeight: Layout.preferredHeight

        readonly property var provider: ProviderRegistry.providerByName(root.selectedProvider)
        readonly property var firstLimit: (provider && provider.limits.length > 0) ? provider.limits[0] : null
        readonly property real frac: firstLimit ? firstLimit.remainingPercent / 100 : 0
        readonly property color brand: root.accentFor(provider, root.enabledIndexOf(root.selectedProvider))
        readonly property string pctText: firstLimit ? (Math.round(firstLimit.remainingPercent) + "%") : "—"
        readonly property bool meterFills: root.compactStyle === "bar"

        RowLayout {
            id: compactRow
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            spacing: 6

            Kirigami.Icon {
                visible: cfg.compact_show_icon !== false
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignVCenter
                source: (compact.provider && compact.provider.brandIconPath)
                        ? compact.provider.brandIconPath
                        : "preferences-system-network"
                active: mouseArea.containsMouse
            }

            PlasmaComponents.Label {
                visible: !!cfg.compact_show_name
                Layout.alignment: Qt.AlignVCenter
                text: compact.provider ? compact.provider.name : ""
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                color: compact.brand
                elide: Text.ElideRight
                Layout.maximumWidth: 56
            }

            UsageMeter {
                id: compactMeter
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: compact.meterFills
                Layout.preferredWidth: compact.meterFills ? 40 : implicitWidth
                Layout.preferredHeight: implicitHeight
                Layout.maximumWidth: compact.meterFills ? -1 : implicitWidth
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
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: implicitWidth
                text: compact.pctText
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                font.weight: Font.DemiBold
                color: compact.brand
            }
        }

        // Tooltip + click handling. PlasmaCore.ToolTipArea is the outer
        // wrapper that owns hover detection and shows the tooltip (works on
        // every Plasma 6 version — unlike PlasmoidItem.toolTipSubText which
        // was missing on 6.7.x). MouseArea is nested inside for clicks;
        // ToolTipArea uses filtersChildMouseEvents so it still sees the hover.
        PlasmaCore.ToolTipArea {
            anchors.fill: parent
            subText: {
                const p = compact.provider
                if (!p) return i18n("No provider")
                const lims = p.limits
                if (!lims || lims.length === 0)
                    return p.statusMessage || i18n("No data")
                const lines = []
                for (let i = 0; i < lims.length; ++i) {
                    const l = lims[i]
                    lines.push((l.label || "?") + ": " + Math.round(l.remainingPercent) + i18n("% left"))
                }
                return lines.join("\n")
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
        }
    }

    // ── Popup expanded ───────────────────────────────────────────────
    fullRepresentation: Item {
        id: expandedView

        readonly property bool dense: !!cfg.expanded_dense || layoutStyle === "dense" || layoutStyle === "list"
        readonly property string layoutStyle: root.expandedStyle
        readonly property bool showCards: layoutStyle === "cards"
                                         || layoutStyle === "dense"
                                         || layoutStyle === "list"
                                         || layoutStyle === ""
        readonly property bool showCircles: layoutStyle === "circles"
        readonly property bool showAscii: layoutStyle === "ascii"
        readonly property int outerPad: dense ? 10 : 14

        // Width: style-aware; height: always hug content (no empty vertical space)
        Layout.preferredWidth: root.expandedContentWidth()
        Layout.minimumWidth: showAscii ? 220 : 280
        Layout.preferredHeight: Math.ceil(contentColumn.implicitHeight + outerPad * 2)
        Layout.minimumHeight: Layout.preferredHeight
        Layout.maximumHeight: Layout.preferredHeight

        // Keep height in sync when providers load / style changes
        Connections {
            target: contentColumn
            function onImplicitHeightChanged() {
                // trigger re-eval of preferredHeight binding via property bump
                expandedView.Layout.preferredHeight = Math.ceil(contentColumn.implicitHeight + expandedView.outerPad * 2)
            }
        }

        // No solid background here — Plasma draws the native translucent
        // Breeze dialog/panel chrome behind fullRepresentation.

        ColumnLayout {
            id: contentColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: expandedView.outerPad
            spacing: expandedView.dense ? 6 : 10

            PlasmaComponents.Label {
                visible: cfg.expanded_show_header !== false
                text: i18n("AI Usage")
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize + 2
                font.weight: Font.DemiBold
                Layout.fillWidth: true
            }

            Repeater {
                model: expandedView.showCards ? ProviderRegistry.enabledProviders : []
                delegate: ProviderCard {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    provider: modelData
                    providerIndex: index
                    accentOverride: root.accentFor(modelData, index)
                    isSelected: modelData && modelData.name === root.selectedProvider
                    dense: expandedView.dense
                    onSwitchTo: {
                        if (modelData)
                            root.selectedProvider = modelData.name
                    }
                }
            }

            Flow {
                id: circleFlow
                Layout.fillWidth: true
                Layout.preferredHeight: expandedView.showCircles ? implicitHeight : 0
                spacing: 10
                visible: expandedView.showCircles
                Repeater {
                    model: expandedView.showCircles ? ProviderRegistry.enabledProviders : []
                    delegate: Item {
                        required property var modelData
                        width: 92
                        height: 100
                        required property int index
                        readonly property var lim: (modelData && modelData.limits && modelData.limits.length)
                                                   ? modelData.limits[0] : null
                        readonly property color brand: root.accentFor(modelData, index)

                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            CircleMeter {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 52
                                height: 52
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

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: expandedView.showAscii ? implicitHeight : 0
                spacing: 3
                visible: expandedView.showAscii
                Repeater {
                    model: expandedView.showAscii ? ProviderRegistry.enabledProviders : []
                    delegate: PlasmaComponents.Label {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        font.family: "monospace"
                        font.pixelSize: 12
                        color: root.accentFor(modelData, index)
                        text: {
                            if (!modelData) return ""
                            const lim = (modelData.limits && modelData.limits.length) ? modelData.limits[0] : null
                            const pct = lim ? Math.round(lim.remainingPercent) : -1
                            const cells = cfg.ascii_width || 10
                            const f = pct < 0 ? 0 : Math.round(cells * pct / 100)
                            let bar = "["
                            for (let i = 0; i < cells; ++i) bar += (i < f) ? "█" : "░"
                            bar += "]"
                            const name = (modelData.name + "            ").slice(0, 12)
                            const p = pct < 0 ? "  —" : ((pct < 10 ? "  " : (pct < 100 ? " " : "")) + pct + "%")
                            return name + " " + bar + " " + p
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
                Layout.topMargin: 2
                spacing: 8
                visible: cfg.expanded_show_footer !== false

                // Translucent button matching the card language: subtle
                // text-color wash at rest, highlight tint on hover/press.
                // This avoids the flat grey pill look of PlasmaComponents.Button
                // sitting on a glassy surface.
                component GlassButton: Button {
                    id: gb
                    property color iconCol: Kirigami.Theme.textColor
                    padding: 8
                    contentItem: RowLayout {
                        spacing: 4
                        Kirigami.Icon {
                            visible: !!gb.icon.name && gb.icon.name.length > 0
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            color: gb.pressed ? Kirigami.Theme.highlightedTextColor
                                  : (gb.hovered ? Kirigami.Theme.highlightColor : gb.iconCol)
                            source: gb.icon.name
                        }
                        Label {
                            text: gb.text
                            color: gb.pressed ? Kirigami.Theme.highlightedTextColor
                                  : (gb.hovered ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor)
                            font.weight: Font.Medium
                        }
                    }
                    background: Rectangle {
                        radius: 6
                        color: gb.pressed
                               ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.35)
                               : (gb.hovered
                                  ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.18)
                                  : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08))
                        border.width: 1
                        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, gb.hovered ? 0.25 : 0.12)
                    }
                }

                GlassButton {
                    text: i18n("Refresh")
                    icon.name: "view-refresh"
                    onClicked: ProviderRegistry.refreshAll()
                }

                Item { Layout.fillWidth: true }

                GlassButton {
                    text: i18n("Settings…")
                    icon.name: "configure"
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
