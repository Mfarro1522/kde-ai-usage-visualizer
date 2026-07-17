import QtQuick
import org.kde.kirigami as Kirigami

// Unified meter: bar | circle | text | ascii | blocks | dots | braille | minimal
Item {
    id: root

    property real fraction: 0
    property color accent: Kirigami.Theme.highlightColor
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
        if (s === "ascii") return "blocks"
        return s
    }

    readonly property bool isBar: mode === "bar"
    readonly property bool isCircle: mode === "circle"
    readonly property bool isText: mode === "text" || mode === "minimal"
    readonly property bool isAscii: mode === "blocks" || mode === "hash"
                                   || mode === "dots" || mode === "braille"

    implicitHeight: {
        if (isCircle) return circleSize
        if (isText || isAscii) return Math.max(14, textMetrics.height)
        return Math.max(barHeight + 2, 10)
    }
    implicitWidth: {
        if (isCircle) return circleSize
        if (isText) return textItem.implicitWidth
        if (isAscii) return asciiItem.implicitWidth
        return 80
    }

    TextMetrics {
        id: textMetrics
        font: textItem.font
        text: "100%"
    }

    // bar — only fills parent when parent gives width
    CapsuleBar {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.barHeight
        visible: root.isBar
        fraction: root.clamped
        accent: root.accent
    }

    CircleMeter {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        width: root.circleSize
        height: root.circleSize
        visible: root.isCircle
        fraction: root.clamped
        accent: root.accent
        showPercent: root.showPercentBeside
        lineWidth: Math.max(2, Math.round(root.circleSize / 6))
    }

    Text {
        id: textItem
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        visible: root.isText
        text: root.mode === "minimal"
              ? Math.round(root.clamped * 100) + ""
              : Math.round(root.clamped * 100) + "% left"
        color: root.accent
        font.weight: Font.DemiBold
        font.pixelSize: 12
    }

    AsciiMeter {
        id: asciiItem
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        visible: root.isAscii
        fraction: root.clamped
        accent: root.accent
        cells: root.asciiCells
        style: root.mode
        showPercent: root.showPercentBeside
    }
}
