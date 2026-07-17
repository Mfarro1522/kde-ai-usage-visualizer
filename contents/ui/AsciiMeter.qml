import QtQuick
import org.kde.kirigami as Kirigami

// Text / block / braille style meters
Item {
    id: root
    property real fraction: 0
    property color accent: Kirigami.Theme.highlightColor
    property color muted: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.35)
    property int cells: 10
    // "blocks" | "hash" | "dots" | "braille" | "bar"
    property string style: "blocks"
    property bool showPercent: false

    readonly property real clamped: Math.max(0, Math.min(1, fraction))
    readonly property int filled: Math.round(clamped * cells)

    implicitHeight: label.implicitHeight
    implicitWidth: label.implicitWidth

    function meterText() {
        const n = Math.max(4, cells)
        const f = Math.max(0, Math.min(n, filled))
        let on = "█", off = "░"
        if (style === "hash") { on = "#"; off = "-" }
        else if (style === "dots") { on = "●"; off = "○" }
        else if (style === "braille") { on = "⣿"; off = "⣀" }
        else if (style === "bar") { on = "="; off = " " }
        else if (style === "blocks") { on = "█"; off = "░" }

        let s = "["
        for (let i = 0; i < n; ++i)
            s += (i < f) ? on : off
        s += "]"
        if (showPercent)
            s += " " + Math.round(clamped * 100) + "%"
        return s
    }

    Text {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        text: root.meterText()
        color: root.accent
        font.family: "monospace"
        font.pixelSize: 11
        font.weight: Font.DemiBold
    }
}
