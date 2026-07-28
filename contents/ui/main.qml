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
    readonly property string colorMode: (cfg.color_mode || (cfg.use_brand_colors === false ? "palette" : "brand")).toLowerCase()
    readonly property string logoTheme: (cfg.logo_theme || "auto").toLowerCase()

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
    function compactAutoContentWidth() {
        const style = compactStyle
        const pad = 8
        const gap = 6
        let width = pad

        if (cfg.compact_show_icon !== false)
            width += (cfg.compact_icon_size || 22) + gap
        if (cfg.compact_show_name)
            width += 52 + gap

        if (style === "circle")
            width += (cfg.compact_circle_size || 18)
        else if (style === "text")
            width += 58
        else if (style === "minimal")
            width += 26
        else if (style === "blocks" || style === "ascii" || style === "hash"
                 || style === "dots" || style === "braille")
            width += Math.max(48, ((cfg.ascii_width || 8) + 2) * 8)
        else
            // Auto mode keeps only a short usable bar; manual mode is handled above.
            width += 28

        if (cfg.compact_show_percent !== false && style !== "text" && style !== "minimal")
            width += gap + 30

        return Math.ceil(Math.max(28, width + pad))
    }

    function compactContentWidth() {
        if (!cfg.compact_auto_width)
            return Math.max(48, cfg.compact_width || 120)
        return compactAutoContentWidth()
    }

    function expandedContentWidth() {
        // The popup has one maintained layout. Keep the user-controlled width
        // while constraining it to the range the focused detail supports.
        return Math.max(320, Math.min(560, cfg.expanded_width || 380))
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
        if (root.expanded) {
            ProviderRegistry.recheckAll()
            // The startup/periodic timer may already have a cycle in flight.
            // Avoid launching the CLI providers twice when the popup opens.
            if (!ProviderRegistry.refreshBusy)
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

        // Fit the indicator exactly in automatic mode; manual mode uses the configured width.
        Layout.preferredWidth: root.compactContentWidth()
        Layout.minimumWidth: root.compactContentWidth()
        Layout.maximumWidth: root.compactContentWidth()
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
            iconSize: cfg.compact_icon_size || 22
            circleSize: cfg.compact_circle_size || 18
            asciiCells: cfg.ascii_width || 8
            logoTheme: root.logoTheme
            refreshing: ProviderRegistry.enabledProviders.some(p => p && p.state === 0)
            // Primary click toggles the popup; middle click refreshes (PLAN §7.1).
            onClicked: root.expanded = !root.expanded
            onMiddleClicked: ProviderRegistry.refreshAll()
        }
    }

    // ── Popup expanded ───────────────────────────────────────────────
    fullRepresentation: Item {
        id: expandedView

        readonly property bool dense: !!cfg.expanded_dense
        readonly property int outerPad: dense ? 10 : 14

        // Width: style-aware; height: always hug content (no empty vertical space)
        Layout.preferredWidth: root.expandedContentWidth()
        Layout.minimumWidth: 320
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
                onConfigureRequested: {
                    const action = Plasmoid.internalAction("configure")
                    if (action) action.trigger()
                }
            }

            // One focused provider at a time. The selector also drives the
            // compact panel representation.
            ColumnLayout {
                Layout.fillWidth: true
                visible: ProviderRegistry.enabledProviders.length > 0
                spacing: expandedView.dense ? 6 : 10

                ProviderSelector {
                    id: providerSelector
                    Layout.fillWidth: true
                    // Explicit height so ColumnLayout never collapses it to 0
                    // even if Flickable.implicitHeight is delayed (Bug A).
                    Layout.preferredHeight: implicitHeight > 0 ? implicitHeight : 36
                    Layout.minimumHeight: Layout.preferredHeight
                    providers: ProviderRegistry.enabledProviders
                    selectedName: root.selectedProvider
                    logoTheme: root.logoTheme
                    accentFor: (provider, index) => root.accentFor(provider, index)
                    onSelected: (name) => {
                        root.selectedProvider = name
                        // plasmoid config — does NOT trigger SecureSettings's
                        // QFileSystemWatcher (which watches ~/.config/aiusage/),
                        // so no infinite loop. cfg lives in desktop-appletsrc.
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

            // ── Footer (Fase 5): native action bar + recovery state ───────
            // PopupFooter keeps native button interaction/accessibility while
            // using theme-derived translucent surfaces for this glass popup.
            PopupFooter {
                Layout.fillWidth: true
                visible: cfg.expanded_show_footer !== false
                         || ProviderRegistry.enabledProviders.length === 0
                refreshing: ProviderRegistry.refreshBusy
                noProviders: ProviderRegistry.enabledProviders.length === 0
                onRefreshRequested: ProviderRegistry.refreshAll()
                onRecoverRequested: ProviderRegistry.recoverQuotas()
                onConfigureRequested: {
                    const action = Plasmoid.internalAction("configure")
                    if (action)
                        action.trigger()
                }
            }
        }
    }
}
