// UiTokens — single source of truth for theme-derived spacing, sizes,
// breakpoints, animation timing and semantic colour roles used across the
// redesigned AI Usage UI.
//
// Design contract (PLAN_REDISENO_UI_KDE.md §6):
//   • NO hardcoded hex colours for text / background. All surface & text
//     colours come from Kirigami.Theme semantic roles.
//   • Brand colour is a SIGNAL (icon, dot, ring fill, bar fill) — never the
//     primary text colour. brandReadable() falls back to the theme text colour
//     when brand lacks contrast.
//   • Sizes are Kirigami.Units, never raw pixels. A handful of persisted
//     "size" config values (compact_width etc.) are logical units, validated
//     against HiDPI by the panel component.
//   • The popup keeps its root background transparent so Plasma draws the
//     native dialog chrome / blur. No shadow is drawn here in the first pass.
//
// Usage: instantiate once per consumer (cheap, and correctly tracks the local
// Kirigami theme ancestor). E.g. inside a component:
//   import ".."
//   UiTokens { id: ui }
//   ... ui.spacingSm ...
// The pure colour-math helpers live in UsageUiModel.js (brandForeground etc.)
// so they are callable from JS without instantiation.

import QtQuick
import org.kde.kirigami as Kirigami

QtObject {
    id: tokens

    // ── Spacing (Kirigami-scaled) ────────────────────────────────────────
    // Prefer these over literal numbers. They scale with the font / gridUnit
    // so the layout stays consistent across Breeze, custom themes and large
    // fonts / HiDPI.
    readonly property int spacingXs: Math.round(Kirigami.Units.smallSpacing * 0.5)
    readonly property int spacingSm: Kirigami.Units.smallSpacing
    readonly property int spacingMd: Kirigami.Units.largeSpacing
    readonly property int spacingLg: Kirigami.Units.largeSpacing * 2
    readonly property int gridUnit: Kirigami.Units.gridUnit

    // Inner padding for cards / surfaces.
    readonly property int padSm: Kirigami.Units.largeSpacing
    readonly property int padMd: Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing

    // ── Radii ─────────────────────────────────────────────────────────────
    // Discrete radii instead of a configurable slider. The native Plasma
    // style already rounds controls; we only round our own Rectangle surfaces.
    readonly property int radiusSm: Math.max(4, Math.round(Kirigami.Units.smallSpacing * 0.8))
    readonly property int radiusMd: Kirigami.Units.largeSpacing
    readonly property int radiusPill: 9999 // fully rounded chip / capsule

    // ── Icon sizes ─────────────────────────────────────────────────────────
    readonly property int iconXs: Math.round(Kirigami.Units.iconSizes.small * 0.66) // ~16
    readonly property int iconSm: Kirigami.Units.iconSizes.small                   // ~22
    readonly property int iconMd: Math.round((Kirigami.Units.iconSizes.small + Kirigami.Units.iconSizes.smallMedium) * 0.5)

    // ── Breakpoints (logical units, derived from gridUnit) ────────────────
    // Used by the popup to decide when to stack the ring above the limit rows
    // vs. lay them side-by-side. Below this width the detail stacks vertically.
    readonly property int popupStackBreakpoint: Kirigami.Units.gridUnit * 22 // ~22gu ≈ 352 @ 16px
    readonly property int popupTargetWidth: Kirigami.Units.gridUnit * 24     // ~384
    readonly property int popupMaxWidth: Kirigami.Units.gridUnit * 28        // ~448

    // ── Animation timing (PLAN §6.3 / Fase 1) ──────────────────────────────
    // Respect "reduce animations" when Plasma/Qt exposes it. Qt 6 exposes the
    // OS setting via QStyleHints::colorScheme etc.; reduce-motion is not yet a
    // first-class Qt property in 6.5, so we expose a single knob components can
    // honour and default it to the Screensaver/Animations available hint.
    readonly property bool reduceMotion: _reduceMotionHint()
    readonly property int durProgress: tokens.reduceMotion ? 0 : 220    // meter fill
    readonly property int durSelection: tokens.reduceMotion ? 0 : 150   // selection highlight
    readonly property int durFade: tokens.reduceMotion ? 0 : 180        // state crossfade

    function _reduceMotionHint() {
        // Qt 6.5+: QUniversalStyleHints has no reduceMotion; leave as false.
        // Plasma's "animations enabled" maps to KConfig, not a QML property we
        // can read portably here, so we err on the side of enabling motion and
        // let individual components opt out. Hook left for future wiring.
        return false
    }

    // ── Semantic colour roles ──────────────────────────────────────────────
    // These wrap Kirigami.Theme so call-sites read intent (surface, muted,
    // divider, success) rather than theme internals. Brand colour is passed in
    // per-provider and validated via brandReadable().
    readonly property color textColor: Kirigami.Theme.textColor
    readonly property color mutedTextColor: Kirigami.Theme.disabledTextColor
    readonly property color positiveColor: Kirigami.Theme.positiveTextColor
    readonly property color negativeColor: Kirigami.Theme.negativeTextColor
    readonly property color neutralColor: Kirigami.Theme.neutralTextColor
    readonly property color highlightColor: Kirigami.Theme.highlightColor
    readonly property color highlightedTextColor: Kirigami.Theme.highlightedTextColor

    // A subtle surface wash for our own Rectangles, derived from text colour so
    // it works in light, dark, high-contrast and translucent themes alike.
    readonly property color surfaceWash: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.06)
    readonly property color surfaceWashStrong: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.12)
    readonly property color dividerColor: Qt.rgba(textColor.r, textColor.g, textColor.b, 0.15)

    // Translucent fills for brand-tinted chips. Caller passes the brand colour.
    function brandWash(brand, alpha) {
        return Qt.rgba(brand.r, brand.g, brand.b, alpha === undefined ? 0.16 : alpha)
    }
}
