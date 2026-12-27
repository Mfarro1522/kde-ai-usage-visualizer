// Settings window. The pages are the ones Plasma shows in its configuration
// dialog (contents/ui/config); PlasmoidCompat.createConfigPage() binds their
// cfg_* properties. The page list mirrors contents/config/config.qml.

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami

Window {
    id: win

    readonly property var pages: [
        { name: i18n("Providers"), icon: "preferences-system-network", source: "Config.qml" },
        { name: i18n("Appearance"), icon: "preferences-desktop-theme", source: "ConfigAppearance.qml" }
    ]
    property int currentIndex: 0
    property Item _page: null

    title: i18n("AI Usage — Settings")
    width: 760
    height: 680
    minimumWidth: 620
    minimumHeight: 420
    color: Kirigami.Theme.backgroundColor

    function open() {
        if (!win.visible) {
            _load()
            shell.decorate(win, Qt.styleHints.colorScheme === Qt.ColorScheme.Dark, false)
        }
        win.show()
        win.raise()
        win.requestActivate()
    }

    function _load() {
        _unload()
        const url = Qt.resolvedUrl("../../contents/ui/config/" + pages[currentIndex].source)
        _page = plasmoid.createConfigPage(url, host)
        if (_page)
            _page.anchors.fill = host
    }

    function _unload() {
        if (_page)
            _page.destroy()
        _page = null
    }

    onCurrentIndexChanged: if (visible) _load()
    // Pages read their values once, so rebuild them on every opening.
    onClosing: _unload()

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 132
            color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g,
                           Kirigami.Theme.textColor.b, 0.04)

            Column {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing

                Repeater {
                    model: win.pages
                    delegate: QQC2.AbstractButton {
                        id: tab
                        required property var modelData
                        required property int index
                        readonly property bool current: index === win.currentIndex

                        width: parent.width
                        height: 72
                        text: modelData.name
                        Accessible.role: Accessible.PageTab
                        onClicked: win.currentIndex = index

                        background: Rectangle {
                            radius: 5
                            color: tab.current || tab.hovered
                                ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g,
                                          Kirigami.Theme.highlightColor.b, tab.current ? 0.25 : 0.12)
                                : "transparent"
                            border.width: tab.current || tab.activeFocus ? 1 : 0
                            border.color: Kirigami.Theme.highlightColor
                        }
                        contentItem: Column {
                            topPadding: 10
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 26
                                height: 26
                                source: tab.modelData.icon
                            }
                            QQC2.Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tab.text
                                color: Kirigami.Theme.textColor
                            }
                        }
                    }
                }
            }
        }

        Kirigami.Separator { Layout.fillHeight: true }

        Item {
            id: host
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: Kirigami.Units.largeSpacing * 2
        }
    }
}
