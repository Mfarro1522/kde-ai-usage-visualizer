import QtQuick
import QtQuick.Layouts

// Unified meter: bar | circle | text | ascii | blocks | dots | braille | minimal
Item {
    id: root

    property real fraction: 0
    property color accent: "#7A69DB"
    property string style: "bar"
    property int barHeight: 6
    property int circleSize: 18
    property int asciiCells: 10
    property bool showPercentBeside: false

    readonly property real clamped: Math.max(0, Math.min(1, fraction))
    readonly property string mode: {
        const s = (style || "bar").toLowerCase()
        if (s === "ring") return "circle"
        if (s === "percent" || s === "number") return "text"
        return s
    }

    implicitHeight: {
        if (mode === "circle") return circleSize
        if (mode === "text" || mode === "minimal") return 16
        if (mode === "ascii" || mode === "blocks" || mode === "hash" || mode === "dots" || mode === "braille")
            return 16
        return Math.max(barHeight, 12)
    }
    implicitWidth: 80

    // bar
    CapsuleBar {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.barHeight
        visible: root.mode === "bar"
        fraction: root.clamped
        accent: root.accent
    }

    // circle
    CircleMeter {
        anchors.verticalCenter: parent.verticalCenter
        width: root.circleSize
        height: root.circleSize
        visible: root.mode === "circle"
        fraction: root.clamped
        accent: root.accent
        showPercent: root.showPercentBeside
    }

    // plain percent text
    Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.mode === "text" || root.mode === "minimal"
        text: root.mode === "minimal"
              ? Math.round(root.clamped * 100) + ""
              : Math.round(root.clamped * 100) + "% left"
        color: root.accent
        font.weight: Font.DemiBold
        font.pixelSize: 12
    }

    // ascii family
    AsciiMeter {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.mode === "ascii" || root.mode === "blocks"
                 || root.mode === "hash" || root.mode === "dots" || root.mode === "braille"
        fraction: root.clamped
        accent: root.accent
        cells: root.asciiCells
        style: root.mode === "ascii" ? "blocks" : root.mode
        showPercent: root.showPercentBeside
    }
}
