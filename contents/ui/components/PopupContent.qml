// PopupContent — everything inside the popup: header, tightest-quota warning,
// provider selector + detail, and footer.
//
// Shared by BOTH hosts, so the popup looks the same on each:
//   • KDE Plasma: contents/ui/main.qml puts it in fullRepresentation;
//   • Windows:    windows/qml/PopupWindow.qml puts it in a frameless window.
//
// The host supplies configuration, selection and accent resolution, and decides
// what "configure" and "select a provider" do. Nothing here may import
// org.kde.plasma.plasmoid or read Plasmoid.*: that module does not exist on
// Windows.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage

ColumnLayout {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    required property var cfg                // configuration keys (contents/config/main.xml)
    property string selectedProvider: ""
    property string logoTheme: "auto"
    property var accentFor: function(provider, index) { return Kirigami.Theme.highlightColor }
    property var enabledIndexOf: function(name) { return 0 }

    signal providerSelected(string name)
    signal configureRequested()

    readonly property bool dense: !!cfg.expanded_dense

    spacing: dense ? 6 : 10

    Component.onCompleted: UpdateManager.start()

    // ── Popup header (Fase 3): title + aggregate sync-health subtitle ──
    PopupHeader {
        visible: root.cfg.expanded_show_header !== false
        Layout.fillWidth: true
        enabledProviders: ProviderRegistry.enabledProviders
        refreshing: ProviderRegistry.refreshBusy
        showTitle: true
        onRefreshRequested: ProviderRegistry.refreshAll()
    }

    UpdateBanner { Layout.fillWidth: true }

    // ── Critical limit summary (Fase 3): "which quota is tightest?" ──
    CriticalLimitSummary {
        Layout.fillWidth: true
        enabledProviders: ProviderRegistry.enabledProviders
        onConfigureRequested: root.configureRequested()
    }

    // One focused provider at a time. The selector also drives the
    // compact panel representation.
    ColumnLayout {
        Layout.fillWidth: true
        visible: ProviderRegistry.enabledProviders.length > 0
        spacing: root.dense ? 6 : 10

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
            onSelected: (name) => root.providerSelected(name)
        }

        ProviderDetail {
            Layout.fillWidth: true
            provider: ProviderRegistry.providerByName(root.selectedProvider)
            accent: root.accentFor(provider, root.enabledIndexOf(root.selectedProvider))
            dense: root.dense
            showResets: root.cfg.expanded_show_resets !== false
            refreshing: ProviderRegistry.refreshBusy
        }
    }

    // ── Footer (Fase 5): native action bar + recovery state ───────
    // PopupFooter keeps native button interaction/accessibility while
    // using theme-derived translucent surfaces for this glass popup.
    PopupFooter {
        Layout.fillWidth: true
        visible: root.cfg.expanded_show_footer !== false
                 || ProviderRegistry.enabledProviders.length === 0
        refreshing: ProviderRegistry.refreshBusy
        noProviders: ProviderRegistry.enabledProviders.length === 0
        onRefreshRequested: ProviderRegistry.refreshAll()
        onRecoverRequested: ProviderRegistry.recoverQuotas()
        onConfigureRequested: root.configureRequested()
    }
}
