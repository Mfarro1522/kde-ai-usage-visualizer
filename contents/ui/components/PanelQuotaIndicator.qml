// PanelQuotaIndicator — the modern, adaptive compact representation for the
// AI Usage widget (PLAN_REDISENO_UI_KDE.md §7.1 / Fase 2).
//
// Differences from the legacy compact block in main.qml:
//   • Shows the TIGHTEST limit of the selected provider (least remaining %),
//     not limits[0]. A provider can have several windows; the panel must flag
//     the one closest to exhaustion.
//   • Integrates the percentage INSIDE the ring when there is room, instead of
//     always appending a separate label.
//   · Adapts by available space / orientation: full row → ring+percent →
//     icon-only fallback (detail lives in the tooltip). It observes the parent
//     Item geometry rather than assuming a 26px panel height.
//   • Renders every operational state (loading / error / stale / no-data)
//     WITHOUT relying on colour alone — uses icons + tooltip text.
//   • Keeps middle-click = refresh (existing behaviour).
//
// It is a pure presenter: the parent supplies provider, accent and callbacks.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import ".."
import "../UsageUiModel.js" as Model

Item {
    id: root

    // Local tokens instance — cheap, and tracks the inherited Kirigami theme
    // (light/dark/high-contrast) correctly for this subtree.
    UiTokens { id: ui }

    // ── Inputs ──────────────────────────────────────────────────────────
    property var provider: null              // Provider gadget or null
    property color accent: Kirigami.Theme.highlightColor
    property string meterStyle: "bar"        // bar | circle | text | minimal | <ascii>
    property bool showIcon: true
    property bool showPercent: true
    property bool showName: false
    property int barHeight: 6
    property int iconSize: 22
    property int circleSize: 18
    property int asciiCells: 8
    property bool refreshing: false          // hint: a cycle is in progress
    property string logoTheme: "auto"         // auto | light | dark

    // ── Signals ─────────────────────────────────────────────────────────
    // The indicator is a pure presenter; clicks bubble up so the embedding
    // representation decides what a primary / middle click does (open popup,
    // refresh…). Keeps the component reusable.
    signal clicked()
    signal middleClicked()

    // ── Derived ─────────────────────────────────────────────────────────
    // Effective available width/height drive the adaptive fallback. We read
    // the parent Item (the compact representation) so we don't hardcode 26px.
    readonly property real availWidth: parent ? parent.width : 120
    readonly property real availHeight: parent ? parent.height : 26

    // Vertical panel ⇒ narrow. Plasma exposes formFactor on the Plasmoid; the
    // parent passes it down implicitly via geometry (width < height).
    readonly property bool vertical: availWidth > 0 && availHeight > availWidth + 1

    // Space tiers (logical units). Below "narrow" we drop to icon-only.
    readonly property bool tight: availWidth < (root.vertical ? availHeight : 56)
    readonly property bool medium: !tight && availWidth < 110

    readonly property var tightest: provider ? Model.tightestLimit(provider) : null
    readonly property real fraction: tightest ? Math.max(0, Math.min(1, tightest.remainingPercent / 100)) : 0
    readonly property int pctValue: tightest ? Model.roundedPercent(tightest.remainingPercent) : -1
    readonly property string pctText: pctValue >= 0 ? (pctValue + "%") : "—"
    readonly property string health: Model.providerHealth(provider, Date.now())

    // Whether the chosen meter style actually fits the ring+percent affordance.
    readonly property bool useRing: meterStyle === "circle"
    readonly property bool useBar: meterStyle === "bar"
    readonly property bool useText: meterStyle === "text" || meterStyle === "minimal"
    readonly property bool useAscii: !useRing && !useBar && !useText

    // Brand readability applies only to text. Meters keep the configured
    // accent even when it would not pass text contrast: they are thick,
    // non-text identity signals and falling back to textColor makes light-theme
    // rings/bars unexpectedly turn black.
    readonly property color brandFg: {
        var fg = Model.brandForeground(accent, Kirigami.Theme.backgroundColor)
        return fg ? fg : ui.textColor
    }
    readonly property color meterColor: accent

    // ── Layout ──────────────────────────────────────────────────────────
    implicitWidth: row.implicitWidth + 8
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: ui.spacingSm

        // Provider identity icon. In tight mode this is the ONLY visible
        // element, so it doubles as the state indicator via its badge.
        Kirigami.Icon {
            readonly property string logoSource: Model.providerLogo(
                root.provider, root.logoTheme, Kirigami.Theme.backgroundColor)
            visible: root.showIcon
            // The provider logo has its own configurable size. Keep it inside
            // the panel's height on vertical/narrow panels, but do not tie it
            // to circleSize: that setting belongs only to the ring meter.
            Layout.preferredWidth: root.tight
                ? Math.min(Math.max(12, root.availHeight - 2), root.iconSize)
                : Math.max(12, root.iconSize)
            Layout.preferredHeight: width
            Layout.alignment: Qt.AlignVCenter
            source: logoSource.length > 0
                    ? logoSource
                    : "preferences-system-network"
            isMask: false
        }

        PlasmaComponents.Label {
            visible: root.showName && !root.tight && !root.medium
            Layout.alignment: Qt.AlignVCenter
            text: root.provider ? root.provider.name : ""
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: root.brandFg
            elide: Text.ElideRight
            Layout.maximumWidth: 56
        }

        // ── Ring with integrated percent ───────────────────────────────
        // When space allows we draw the percentage INSIDE the ring. Below a
        // threshold we render the ring alone and put the number in a label or
        // the tooltip.
        Item {
            visible: root.useRing && !root.tight
            Layout.preferredWidth: ringSize
            Layout.preferredHeight: ringSize
            Layout.alignment: Qt.AlignVCenter
            readonly property int ringSize: {
                var base = root.circleSize
                if (root.vertical) base = Math.min(base, root.availWidth - 6)
                return Math.max(14, base)
            }

            Canvas {
                id: ring
                anchors.fill: parent
                property real frac: root.fraction
                property color fg: root.meterColor
                property color track: ui.dividerColor
                onFracChanged: requestPaint()
                onFgChanged: requestPaint()
                onTrackChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.reset()
                    var w = width, h = height
                    var cx = w / 2, cy = h / 2
                    var r = Math.max(2, Math.min(w, h) / 2 - lineWidth / 2 - 1)
                    var lw = Math.max(2, r * 0.22)
                    // track
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                    ctx.strokeStyle = Model.canvasColor(track)
                    ctx.lineWidth = lw
                    ctx.stroke()
                    // progress from top
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0, Math.min(1, frac)))
                    ctx.strokeStyle = Model.canvasColor(fg)
                    ctx.lineWidth = lw
                    ctx.lineCap = "round"
                    ctx.stroke()
                }
                readonly property real lineWidth: Math.max(2, (Math.min(width, height) / 2 - 1) * 0.22)
            }

            PlasmaComponents.Label {
                anchors.centerIn: parent
                visible: root.showPercent && parent.width >= 30
                text: root.pctText
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize - 2
                font.weight: Font.DemiBold
                color: root.meterColor
            }
        }

        // ── Bar ─────────────────────────────────────────────────────────
        Rectangle {
            visible: root.useBar && !root.tight
            Layout.fillWidth: true
            Layout.preferredWidth: root.vertical ? 4 : Math.max(28, root.availWidth - 48)
            Layout.preferredHeight: root.barHeight
            Layout.alignment: Qt.AlignVCenter
            radius: height / 2
            color: ui.dividerColor
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * root.fraction
                radius: parent.radius
                color: root.brandFg
                Behavior on width { NumberAnimation { duration: ui.durProgress; easing.type: Easing.OutCubic } }
            }
        }

        // ── Text / minimal ──────────────────────────────────────────────
        PlasmaComponents.Label {
            visible: root.useText && !root.tight
            Layout.alignment: Qt.AlignVCenter
            text: root.pctText
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.weight: Font.DemiBold
            color: root.brandFg
        }

        // ── Percent label for bar/ring when not integrated ──────────────
        PlasmaComponents.Label {
            visible: root.showPercent && (root.useBar || (root.useRing && ring.width < 30)) && !root.tight && !root.medium
            Layout.alignment: Qt.AlignVCenter
            text: root.pctText
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            font.weight: Font.DemiBold
            color: root.brandFg
        }

        // ── ASCII family (kept as a configurable, not default) ──────────
        PlasmaComponents.Label {
            visible: root.useAscii && !root.tight
            Layout.alignment: Qt.AlignVCenter
            font.family: "monospace"
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            color: root.brandFg
            text: {
                if (root.pctValue < 0) return "[—]"
                var cells = root.asciiCells
                var f = Math.round(cells * root.pctValue / 100)
                var s = "["
                for (var i = 0; i < cells; ++i) s += (i < f) ? "█" : "░"
                s += "]"
                return s
            }
        }
    }

    // State badge: an unobtrusive dot/indicator overlaid when health is not
    // "active", so the panel communicates trouble without colour-only cues.
    // In tight (icon-only) mode this badge is the ONLY signal.
    Rectangle {
        visible: root.health !== "active" && root.health !== "loading"
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 2
        width: 6; height: 6; radius: 3
        color: root.health === "error" ? ui.negativeColor
               : root.health === "stale" ? ui.neutralColor
               : ui.mutedTextColor
        Accessible.name: i18n("Status indicator")
    }

    // Busy spinner while loading without cache.
    QQC2.BusyIndicator {
        visible: root.health === "loading"
        anchors.centerIn: parent
        implicitWidth: Math.min(parent.height, 16)
        implicitHeight: implicitWidth
        running: visible
    }

    // Empty-state placeholder glyph when there is no provider/data at all.
    PlasmaComponents.Label {
        visible: !root.provider || root.health === "empty"
        anchors.centerIn: parent
        text: "—"
        color: ui.mutedTextColor
    }

    // ── Tooltip ─────────────────────────────────────────────────────────
    // PLAN §7.1: tooltip must surface provider, tightest window, other windows,
    // age, and error/stale notes. Built so the mainText/subText are plain text
    // (no HTML) so they read well in every theme.
    PlasmaCore.ToolTipArea {
        anchors.fill: parent
        mainText: root.provider ? root.provider.name : i18n("No provider")
        subText: {
            if (!root.provider) return i18n("Open Settings to enable a provider.")
            if (root.health === "loading") return i18n("Updating…")
            var lims = Model.validLimits(root.provider)
            if (lims.length === 0) {
                return root.provider.statusMessage || i18n("No data")
            }
            var lines = []
            // tightest first
            var t = root.tightest
            if (t) lines.push(i18n("Tightest: %1 — %2% left", t.label, Model.roundedPercent(t.remainingPercent)))
            for (var i = 0; i < lims.length; ++i) {
                if (lims[i] === t) continue
                lines.push(i18n("%1: %2% left", lims[i].label, Model.roundedPercent(lims[i].remainingPercent)))
            }
            // age note
            if (root.provider.lastUpdated) {
                var ageMs = Date.now() - root.provider.lastUpdated.getTime()
                var parts = Model.ageParts(ageMs)
                if (parts.unit === "now") lines.push(i18n("updated just now"))
                else if (parts.unit === "minutes") lines.push(i18n("updated %1m ago", parts.value))
                else if (parts.unit === "hours") lines.push(i18n("updated %1h ago", parts.value))
                else lines.push(i18n("updated %1d ago", parts.value))
            }
            if (root.health === "stale") lines.push(i18n("Data may be outdated"))
            if (root.health === "error") lines.push(i18n("Last update failed — showing cached data"))
            return lines.join("\n")
        }

        // Clicks are nested INSIDE ToolTipArea so the tooltip's hover detection
        // (it uses filtersChildMouseEvents) keeps working. This mirrors the
        // proven pattern from the legacy compact block.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (mouse.button === Qt.MiddleButton)
                    root.middleClicked()
                else
                    root.clicked()
            }
        }
    }
}
