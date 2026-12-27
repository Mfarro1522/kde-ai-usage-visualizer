// Frameless popup next to the tray icon. The content is the shared
// PopupContent.qml; this file only does what Plasma's applet popup does itself:
// placement, background, closing on focus loss or Escape.

import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage
import "../../contents/ui/components"

Window {
    id: win

    property alias cfg: content.cfg
    property alias selectedProvider: content.selectedProvider
    property alias logoTheme: content.logoTheme
    property alias accentFor: content.accentFor
    property alias enabledIndexOf: content.enabledIndexOf
    signal providerSelected(string name)
    signal configureRequested()

    readonly property int outerPad: content.dense ? 10 : 14
    property double _hiddenAt: 0

    title: i18n("AI Usage")
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: Kirigami.Theme.backgroundColor
    width: Math.max(320, Math.min(560, cfg.expanded_width || 380))
    height: Math.ceil(content.implicitHeight + outerPad * 2)

    function toggle() {
        if (win.visible) {
            win.hide()
            return
        }
        // Clicking the icon while the popup is open first takes its focus away,
        // which already hid it. That click means "close", not "open again".
        if (Date.now() - win._hiddenAt < 300)
            return
        win._place()
        win.show()
        win.raise()
        win.requestActivate()
        ProviderRegistry.recheckAll()
        if (!ProviderRegistry.refreshBusy)
            ProviderRegistry.refreshAll()
    }

    function _place() {
        const pos = shell.popupPosition(win.width, win.height)
        win.x = pos.x
        win.y = pos.y
        shell.decorate(win, Qt.styleHints.colorScheme === Qt.ColorScheme.Dark, true)
    }

    // Stay attached to the taskbar while the content grows or shrinks.
    onHeightChanged: if (visible) _place()
    onWidthChanged: if (visible) _place()
    onActiveChanged: if (!active && visible) hide()
    onVisibleChanged: if (!visible) _hiddenAt = Date.now()

    Shortcut {
        sequences: [StandardKey.Cancel]
        onActivated: win.hide()
    }

    PopupContent {
        id: content
        cfg: ({})
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: win.outerPad
        onProviderSelected: (name) => win.providerSelected(name)
        onConfigureRequested: win.configureRequested()
    }
}
