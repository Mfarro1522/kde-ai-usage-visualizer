import QtQuick
import org.kde.kirigami as Kirigami

// Circular ring progress. fraction 0..1
Item {
    id: root
    property real fraction: 0
    property color accent: Kirigami.Theme.highlightColor
    property color track: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.15)
    property real lineWidth: 3
    property bool showPercent: false
    property color textColor: accent

    implicitWidth: 20
    implicitHeight: 20

    readonly property real clamped: Math.max(0, Math.min(1, fraction))

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d")
            const w = width, h = height
            const cx = w / 2, cy = h / 2
            const r = Math.min(w, h) / 2 - root.lineWidth
            ctx.clearRect(0, 0, w, h)
            ctx.lineWidth = root.lineWidth
            ctx.lineCap = "round"

            // track
            ctx.beginPath()
            ctx.strokeStyle = root.track
            ctx.arc(cx, cy, r, 0, Math.PI * 2)
            ctx.stroke()

            // progress (start at top)
            if (root.clamped > 0.001) {
                ctx.beginPath()
                ctx.strokeStyle = root.accent
                const start = -Math.PI / 2
                const end = start + Math.PI * 2 * root.clamped
                ctx.arc(cx, cy, r, start, end)
                ctx.stroke()
            }
        }
    }

    onFractionChanged: canvas.requestPaint()
    onAccentChanged: canvas.requestPaint()
    onTrackChanged: canvas.requestPaint()
    onLineWidthChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Text {
        anchors.centerIn: parent
        visible: root.showPercent
        text: Math.round(root.clamped * 100)
        font.pixelSize: Math.max(7, Math.round(root.height * 0.38))
        font.weight: Font.DemiBold
        color: root.textColor
    }
}
