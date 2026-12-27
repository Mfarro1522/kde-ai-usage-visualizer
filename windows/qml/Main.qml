// Root of the Windows app: the counterpart of contents/ui/main.qml, with a tray
// icon instead of a panel widget.
//
// accentFor(), enabledIndexOf() and resolveSelection() mirror the functions of
// the same name in contents/ui/main.qml. Keep them in step.
//
// Context properties, set in windows/src/app.cpp: plasmoid, trayIcon, shell, and
// the i18n() functions.

import QtQuick
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage
import "../../contents/ui/colorThemes.js" as Themes
import "../../contents/ui/UsageUiModel.js" as Model

Item {
    id: root

    readonly property var cfg: plasmoid.configuration
    property string selectedProvider: ""

    readonly property string colorMode: (cfg.color_mode || (cfg.use_brand_colors === false ? "palette" : "brand")).toLowerCase()
    readonly property string logoTheme: (cfg.logo_theme || "auto").toLowerCase()

    property alias popup: popup
    property alias settings: settings

    function accentFor(provider, index) {
        if (!provider || colorMode === "theme")
            return Kirigami.Theme.highlightColor
        if (colorMode === "palette")
            return Themes.colorAt(cfg.palette_family || "pastel", cfg.palette_variant || 0, index || 0)
        return provider.accentColor || Kirigami.Theme.highlightColor
    }

    function enabledIndexOf(name) {
        const list = ProviderRegistry.enabledProviders
        for (let i = 0; i < list.length; ++i)
            if (list[i] && list[i].name === name)
                return i
        return 0
    }

    function resolveSelection() {
        if (root.selectedProvider) {
            const cur = ProviderRegistry.providerByName(root.selectedProvider)
            if (cur && cur.enabled)
                return
        }
        root.selectProvider(Model.safeSelectedProvider(
            ProviderRegistry.providers, cfg.selected_provider || root.selectedProvider))
    }

    function selectProvider(name) {
        root.selectedProvider = name
        if (name && cfg.selected_provider !== name)
            cfg.selected_provider = name
    }

    function openSettings() {
        popup.hide()
        settings.open()
    }

    Component.onCompleted: resolveSelection()

    Connections {
        target: ProviderRegistry
        function onProvidersChanged() { root.resolveSelection() }
        function onSettingsChangedExternally() {
            root.resolveSelection()
            ProviderRegistry.refreshAll()
        }
    }

    Timer {
        interval: Math.max(60, root.cfg.refresh_interval || 60) * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: ProviderRegistry.refreshAll()
    }

    // ── Tray icon ───────────────────────────────────────────────────────
    // Like the Plasma panel, it shows the tightest limit of the selected provider.
    QtObject {
        id: indicator

        // Re-evaluated on every providersChanged, which each provider update emits.
        readonly property var provider: {
            ProviderRegistry.providers
            return ProviderRegistry.providerByName(root.selectedProvider)
        }
        readonly property var tightest: provider ? Model.tightestLimit(provider) : null
        readonly property string health: Model.providerHealth(provider, Date.now())
        readonly property int percent: tightest ? Model.roundedPercent(tightest.remainingPercent) : -1
        readonly property string logoTheme: root.logoTheme === "auto"
            ? (trayIcon.taskbarIsLight ? "light" : "dark") : root.logoTheme

        readonly property string toolTip: {
            if (!provider)
                return i18n("AI Usage") + "\n" + i18n("Open Settings to enable a provider.")
            const lines = [provider.name]
            for (const limit of Model.validLimits(provider))
                lines.push(i18n("%1: %2% left", limit.label, Model.roundedPercent(limit.remainingPercent)))
            if (lines.length === 1)
                lines.push(provider.statusMessage || i18n("No data"))
            else if (health === "stale")
                lines.push(i18n("Data may be outdated"))
            return lines.join("\n")
        }
    }

    Binding { target: trayIcon; property: "percent"; value: indicator.percent }
    Binding { target: trayIcon; property: "health"; value: indicator.health }
    Binding { target: trayIcon; property: "toolTip"; value: indicator.toolTip }
    Binding { target: trayIcon; property: "meterStyle"; value: (root.cfg.compact_style || "bar").toLowerCase() }
    Binding { target: trayIcon; property: "showLogo"; value: root.cfg.compact_show_icon !== false }
    Binding {
        target: trayIcon; property: "accent"
        value: root.accentFor(indicator.provider, root.enabledIndexOf(root.selectedProvider))
    }
    Binding {
        target: trayIcon; property: "logoPath"
        value: Model.providerLogo(indicator.provider, indicator.logoTheme, null)
    }

    Connections {
        target: trayIcon
        function onToggleRequested() { popup.toggle() }
        function onRefreshRequested() { ProviderRegistry.refreshAll() }
        function onConfigureRequested() { root.openSettings() }
    }

    // ── Windows ─────────────────────────────────────────────────────────
    PopupWindow {
        id: popup
        cfg: root.cfg
        selectedProvider: root.selectedProvider
        logoTheme: root.logoTheme
        accentFor: (provider, index) => root.accentFor(provider, index)
        enabledIndexOf: (name) => root.enabledIndexOf(name)
        onProviderSelected: (name) => root.selectProvider(name)
        onConfigureRequested: root.openSettings()
    }

    SettingsWindow { id: settings }
}
