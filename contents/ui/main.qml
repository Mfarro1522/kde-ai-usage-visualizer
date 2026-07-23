import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage
import "colorThemes.js" as Themes
import "UsageUiModel.js" as Model
import "components"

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

    // ── Persistent selection (PLAN §7.1) ────────────────────────────────
    // selected_provider is a non-sensitive key. Rules:
    //   • on startup, restore the saved selection if still valid;
    //   • if it vanished (disabled), fall back to first enabled-with-data;
    //   • if a provider reappears later, do NOT steal back a choice the user
    //     made afterwards (that's why we only re-resolve when current is unset
    //     or points at a provider that is no longer enabled).
    function resolveSelection() {
        const list = ProviderRegistry.providers
        const configured = cfg.selected_provider || ""
        // Keep current if still enabled.
        if (root.selectedProvider) {
            const cur = ProviderRegistry.providerByName(root.selectedProvider)
            if (cur && cur.enabled)
                return
        }
        const resolved = Model.safeSelectedProvider(list, configured || root.selectedProvider)
        if (resolved && resolved !== root.selectedProvider) {
            root.selectedProvider = resolved
            cfg.selected_provider = resolved
        } else if (!resolved && root.selectedProvider) {
            root.selectedProvider = ""
        }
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
        if (style === "overview" || style === "")
            // PLAN §7.2: target ~380–440 logical units.
            return Math.max(340, Math.min(440, cfg.expanded_width || 400))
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
        resolveSelection()
    }

    // Re-resolve selection whenever the registry changes (enable toggles,
    // external settings writes). PLAN §7.1 fallback rules. The external-write
    // handler also triggers a refresh (the Settings dialog is a separate
    // process, so we react instantly instead of polling).
    Connections {
        target: ProviderRegistry
        function onProvidersChanged() { root.resolveSelection() }
        function onSettingsChangedExternally() {
            root.resolveSelection()
            ProviderRegistry.refreshAll()
        }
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
    // process) writes new enable flags or credentials — handled above together
    // with selection resolution.

    onExpandedChanged: {
        if (expanded) {
            ProviderRegistry.recheckAll()
            ProviderRegistry.refreshAll()
        }
    }

    // ── Panel compact ────────────────────────────────────────────────
    // Phase 2 redesign: the modern adaptive indicator component owns all
    // presentation (ring with integrated percent, bar, icon-only fallback,
    // state badge, rich tooltip). This wrapper supplies data + click handling
    // and keeps the geometry contracts Plasma expects (Layout hints).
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
        readonly property color brand: root.accentFor(provider, root.enabledIndexOf(root.selectedProvider))

        PanelQuotaIndicator {
            id: indicator
            anchors.fill: parent
            provider: compact.provider
            accent: compact.brand
            meterStyle: root.compactStyle
            showIcon: cfg.compact_show_icon !== false
            showPercent: cfg.compact_show_percent !== false
            showName: !!cfg.compact_show_name
            barHeight: cfg.compact_bar_height || 6
            circleSize: cfg.compact_circle_size || 18
            asciiCells: cfg.ascii_width || 8
            refreshing: ProviderRegistry.enabledProviders.some(p => p && p.state === 0)
            // Primary click toggles the popup; middle click refreshes (PLAN §7.1).
            onClicked: root.expanded = !root.expanded
            onMiddleClicked: ProviderRegistry.refreshAll()
        }
    }

    // ── Popup expanded ───────────────────────────────────────────────
    fullRepresentation: Item {
        id: expandedView

        readonly property bool dense: !!cfg.expanded_dense || layoutStyle === "dense" || layoutStyle === "list"
        readonly property string layoutStyle: root.expandedStyle
        // "overview" is the redesigned summary+detail layout (Fase 4). It is
        // the default for fresh installs; legacy styles stay available in the
        // Advanced section of Appearance (PLAN §9 Fase 4 / §10).
        readonly property bool showOverview: layoutStyle === "overview" || layoutStyle === ""
        readonly property bool showCards: !showOverview && (layoutStyle === "cards"
                                         || layoutStyle === "dense"
                                         || layoutStyle === "list")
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

            // ── Popup header (Fase 3): title + aggregate sync-health subtitle ──
            PopupHeader {
                visible: cfg.expanded_show_header !== false
                Layout.fillWidth: true
                enabledProviders: ProviderRegistry.enabledProviders
                refreshing: ProviderRegistry.refreshBusy
                showTitle: true
                onRefreshRequested: ProviderRegistry.refreshAll()
            }

            // ── Critical limit summary (Fase 3): "which quota is tightest?" ──
            CriticalLimitSummary {
                Layout.fillWidth: true
                enabledProviders: ProviderRegistry.enabledProviders
                accentFor: (provider, index) => root.accentFor(provider, index)
                refreshing: ProviderRegistry.refreshBusy
                onConfigureRequested: {
                    const action = Plasmoid.internalAction("configure")
                    if (action) action.trigger()
                }
                onProviderSelected: (name) => { root.selectedProvider = name }
            }

            // ── Overview layout (Fase 4): selector + focused detail ───────
            // Replaces the wall of cards with compact navigation. One provider
            // detailed at a time; the selector drives selectedProvider, which
            // also updates the compact representation (PLAN §7.2).
            ColumnLayout {
                Layout.fillWidth: true
                visible: expandedView.showOverview && ProviderRegistry.enabledProviders.length > 0
                spacing: expandedView.dense ? 6 : 10

                ProviderSelector {
                    id: providerSelector
                    Layout.fillWidth: true
                    providers: ProviderRegistry.enabledProviders
                    selectedName: root.selectedProvider
                    accentFor: (provider, index) => root.accentFor(provider, index)
                    onSelected: (name) => {
                        root.selectedProvider = name
                        cfg.selected_provider = name
                    }
                }

                ProviderDetail {
                    Layout.fillWidth: true
                    provider: ProviderRegistry.providerByName(root.selectedProvider)
                    accent: root.accentFor(provider, root.enabledIndexOf(root.selectedProvider))
                    dense: expandedView.dense
                    showResets: cfg.expanded_show_resets !== false
                    refreshing: ProviderRegistry.refreshBusy
                }
            }

            // ── Legacy card layout (transition, PLAN §9 Fase 4) ────────────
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
