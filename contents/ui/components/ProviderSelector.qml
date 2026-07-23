// ProviderSelector — horizontal, scrollable list of provider tabs
// (PLAN_REDISENO_UI_KDE.md §7.2 / Fase 4).
//
// Replaces the "wall of cards" with compact navigation. Accessible: each tab
// is a real button, arrow keys move between them, Enter/Space activates. When
// there are more providers than fit, a horizontal ScrollView handles overflow
// without a custom scrollbar (native Plasma styling). Brand colour stays on
// the per-button icon/dot; the selected tab is marked by the theme highlight.

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ".."

FocusScope {
    id: root

    // ── Inputs ──────────────────────────────────────────────────────────
    property var providers: []              // enabled Provider gadgets, in order
    property string selectedName: ""
    property var accentFor: function(provider, index) { return Kirigami.Theme.highlightColor }

    signal selected(string name)

    // Bug A fix: original used scroller.implicitHeight where scroller had
    // anchors.fill: parent, hence implicitHeight == 0 → parent collapses to 0
    // and tabs invisible. Height now comes from the real Row content.
    implicitHeight: rowLayout.implicitHeight > 0 ? rowLayout.implicitHeight : 36
    implicitWidth: 0 // fill via Layout

    function _index() {
        for (var i = 0; i < root.providers.length; ++i)
            if (root.providers[i] && root.providers[i].name === root.selectedName)
                return i
        return -1
    }

    // ── Horizontal scrollable row ───────────────────────────────────────
    // Use a Flickable directly rather than ScrollView so the row lays out in
    // one line and scrolls only horizontally; vertical scroll is disabled.
    Flickable {
        id: scroller
        anchors.fill: parent
        contentWidth: rowLayout.implicitWidth
        contentHeight: rowLayout.implicitHeight
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        // Keyboard left/right move focus between tabs (handled per-button via
        // the FocusScope); wheel scrolls horizontally.
        WheelHandler {
            // Fix: target: null is invalid and disables handler in Qt 6.7+.
            // Default parent is the Flickable item itself.
            onWheel: (event) => {
                var maxX = Math.max(0, scroller.contentWidth - scroller.width)
                var newX = scroller.contentX + event.angleDelta.y
                if (newX < 0) newX = 0
                if (newX > maxX) newX = maxX
                scroller.contentX = newX
            }
        }

        RowLayout {
            id: rowLayout
            height: parent.height
            spacing: uiTokens.spacingXs
            Repeater {
                model: root.providers
                delegate: ProviderSelectorButton {
                    required property var modelData
                    required property int index
                    provider: modelData
                    brand: root.accentFor(modelData, index)
                    selected: modelData && modelData.name === root.selectedName
                    Layout.alignment: Qt.AlignVCenter
                    onClicked: if (modelData) root.selected(modelData.name)
                    // Arrow-key navigation between siblings (PLAN §6.6).
                    Keys.onLeftPressed: (event) => {
                        var prev = index - 1
                        if (prev >= 0) root._focusButton(prev)
                        event.accepted = true
                    }
                    Keys.onRightPressed: (event) => {
                        var next = index + 1
                        if (next < root.providers.length) root._focusButton(next)
                        event.accepted = true
                    }
                    Keys.onEnterPressed: if (modelData) root.selected(modelData.name)
                    Keys.onSpacePressed: if (modelData) root.selected(modelData.name)
                }
            }
        }
    }

    function _focusButton(i) {
        var btn = rowLayout.children[i]
        if (btn) btn.forceActiveFocus()
    }

    Component.onCompleted: {
        // Focus the selected tab if any, so keyboard nav starts sensibly.
        var i = root._index()
        if (i >= 0) root._focusButton(i)
    }

    UiTokens { id: uiTokens }
}
