// Pure, side-effect-free helpers for the AI Usage UI.
//
// These functions operate on plain JS objects shaped like the C++ Provider /
// UsageLimit gadgets (see src/provider.h). They never touch the network,
// settings, or QML theme — that keeps them unit-testable in isolation
// (tests/cpp loads this file via QJSEngine) and lets the popup / panel
// components stay dumb presenters.
//
// State enum mirrors ProviderState in src/provider.h:
//   Loading=0  Active=1  Error=2  Unavailable=3
//
// Translatable *phrases* are intentionally NOT built here: these helpers
// return raw numbers / unit tokens, and the QML layer composes the i18n()
// string. That keeps pluralisation and catalogue extraction in QML.

.pragma library

var STATE_LOADING = 0
var STATE_ACTIVE = 1
var STATE_ERROR = 2
var STATE_UNAVAILABLE = 3

// Decide which contrast variant of a provider logo belongs on the current
// Kirigami background. "light" and "dark" describe the desktop theme, not
// the ink colour of the asset. A manual preference bypasses detection.
function effectiveLogoTheme(preference, background) {
    var requested = (preference || "auto").toLowerCase()
    if (requested === "light" || requested === "dark")
        return requested
    if (!background)
        return "dark"

    function linear(c) {
        return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)
    }
    var luminance = 0.2126 * linear(background.r)
                  + 0.7152 * linear(background.g)
                  + 0.0722 * linear(background.b)
    return luminance >= 0.45 ? "light" : "dark"
}

function providerLogo(provider, preference, background) {
    if (!provider)
        return ""
    var theme = effectiveLogoTheme(preference, background)
    if (theme === "light")
        return provider.brandIconLightPath || provider.brandIconDarkPath
               || provider.brandIconPath || ""
    return provider.brandIconDarkPath || provider.brandIconPath
           || provider.brandIconLightPath || ""
}

// A limit is only meaningful when it has a positive total. The C++ percent()
// returns 0 for total<=0 which would masquerade as "100% left" — so callers
// must filter through validLimits() before comparing remainingPercent.
function validLimits(provider) {
    if (!provider || !provider.limits)
        return []
    var out = []
    for (var i = 0; i < provider.limits.length; ++i) {
        var l = provider.limits[i]
        if (l && l.total > 0)
            out.push(l)
    }
    return out
}

// The single tightest (least remaining) valid limit of one provider, or null.
function tightestLimit(provider) {
    var lims = validLimits(provider)
    var best = null
    for (var i = 0; i < lims.length; ++i) {
        var l = lims[i]
        var rem = l.remainingPercent
        if (rem === undefined || rem === null || isNaN(rem))
            continue
        if (!best || rem < best.remainingPercent)
            best = l
    }
    return best
}

// Aggregate across enabled providers. Returns { provider, limit, remainingPercent }
// for the global tightest, or null when nothing has valid data.
function globalTightest(providers) {
    if (!providers || providers.length === 0)
        return null
    var winner = null
    for (var i = 0; i < providers.length; ++i) {
        var p = providers[i]
        if (!p || !p.enabled || !p.available)
            continue
        var lim = tightestLimit(p)
        if (!lim)
            continue
        if (!winner || lim.remainingPercent < winner.limit.remainingPercent)
            winner = { provider: p, limit: lim, remainingPercent: lim.remainingPercent }
    }
    return winner
}

// Coarse health bucket for a single provider, used to pick icons / copy.
// Returns one of: "loading", "active", "stale", "error", "unavailable", "empty".
// STALE_MS = how old cached data may be before we warn the user.
var STALE_MS = 6 * 60 * 60 * 1000 // 6 hours

function providerHealth(provider, nowMs) {
    if (!provider)
        return "empty"
    if (provider.state === STATE_UNAVAILABLE || provider.available === false)
        return "unavailable"
    if (provider.state === STATE_ERROR)
        return "error"
    var hasData = validLimits(provider).length > 0
    if (provider.state === STATE_LOADING && !hasData)
        return "loading"
    if (!hasData)
        return "empty"
    if (nowMs !== undefined && provider.lastUpdated) {
        var ts = (provider.lastUpdated instanceof Date)
                 ? provider.lastUpdated.getTime()
                 : provider.lastUpdated
        if (typeof ts === "number" && (nowMs - ts) > STALE_MS)
            return "stale"
    }
    return "active"
}

// Aggregate sync health for the popup header. Conservative: the reported
// freshness reflects the OLDEST data we are showing, never the newest, so we
// never claim "synced now" when only one of three providers updated.
//
// Returns:
//   { enabledCount, dataCount, errorCount, unavailableCount, loadingCount,
//     anyLoading, anyError, partial, ageMs, category }
// category ∈ "now" | "minutes" | "hours" | "stale" | "none"
function freshness(providers, nowMs) {
    var r = {
        enabledCount: 0, dataCount: 0, errorCount: 0,
        unavailableCount: 0, loadingCount: 0,
        anyLoading: false, anyError: false, partial: false,
        ageMs: null, category: "none"
    }
    if (!providers || providers.length === 0)
        return r

    var oldestTs = null
    for (var i = 0; i < providers.length; ++i) {
        var p = providers[i]
        if (!p || !p.enabled)
            continue
        r.enabledCount++
        var health = providerHealth(p, nowMs)
        if (health === "error") { r.errorCount++; r.anyError = true }
        else if (health === "unavailable") { r.unavailableCount++ }
        else if (health === "loading") { r.loadingCount++; r.anyLoading = true }
        if (validLimits(p).length > 0) {
            r.dataCount++
            if (p.lastUpdated) {
                var ts = (p.lastUpdated instanceof Date)
                         ? p.lastUpdated.getTime()
                         : p.lastUpdated
                if (typeof ts === "number") {
                    if (oldestTs === null || ts < oldestTs)
                        oldestTs = ts
                }
            }
        }
    }
    // partial = some enabled providers contribute data but others failed / are
    // still loading / are unavailable, so the picture is incomplete.
    r.partial = r.dataCount > 0 && (r.anyError || r.anyLoading ||
                                    (r.dataCount + r.errorCount + r.unavailableCount) < r.enabledCount)
    if (oldestTs !== null && typeof nowMs === "number") {
        r.ageMs = Math.max(0, nowMs - oldestTs)
        if (r.ageMs < 60 * 1000) r.category = "now"
        else if (r.ageMs < 60 * 60 * 1000) r.category = "minutes"
        else if (r.ageMs < STALE_MS) r.category = "hours"
        else r.category = "stale"
    } else if (r.dataCount > 0) {
        r.category = "hours" // data present but no timestamp — be conservative
    }
    return r
}

// Resolve the persisted selection against the current enabled set.
// Plan §7.1: keep it if still enabled; otherwise fall back to the first
// enabled provider that actually has data, then any enabled, then "" (empty
// state). Re-appearance does NOT steal back a user's later choice — that is
// the caller's responsibility (only call this when the selection is unset or
// its provider vanished).
function safeSelectedProvider(providers, configuredName) {
    if (!providers || providers.length === 0)
        return ""
    if (configuredName) {
        for (var i = 0; i < providers.length; ++i) {
            var p = providers[i]
            if (p && p.enabled && p.name === configuredName)
                return p.name
        }
    }
    for (var j = 0; j < providers.length; ++j) {
        var q = providers[j]
        if (q && q.enabled && validLimits(q).length > 0)
            return q.name
    }
    for (var k = 0; k < providers.length; ++k) {
        var s = providers[k]
        if (s && s.enabled)
            return s.name
    }
    return ""
}

// Visual severity for a remainingPercent value. Plan §7.2 thresholds:
//   normal   > 40%
//   attention 15–40%
//   critical < 15%
// Kept conservative and NOT auto-applied to brand colour: the caller decides
// whether to surface it.
function severity(remainingPercent) {
    if (remainingPercent === null || remainingPercent === undefined || isNaN(remainingPercent))
        return "normal"
    if (remainingPercent < 15) return "critical"
    if (remainingPercent <= 40) return "attention"
    return "normal"
}

// Age formatting that defers phrasing to QML i18n. Returns {value, unit}
// where unit ∈ "now" | "minutes" | "hours" | "days", value is an integer
// (ignored for "now"). QML maps unit → i18n("updated just now") /
// i18n("updated %1m ago", value) etc.
function ageParts(ageMs) {
    if (ageMs === null || ageMs === undefined || isNaN(ageMs) || ageMs < 0)
        return { value: 0, unit: "now" }
    var secs = Math.floor(ageMs / 1000)
    if (secs < 60) return { value: 0, unit: "now" }
    if (secs < 3600) return { value: Math.floor(secs / 60), unit: "minutes" }
    if (secs < 86400) return { value: Math.floor(secs / 3600), unit: "hours" }
    return { value: Math.floor(secs / 86400), unit: "days" }
}

// Round a remainingPercent to a whole number for display; returns null for
// non-numeric input so callers can render an em-dash placeholder.
function roundedPercent(remainingPercent) {
    if (remainingPercent === null || remainingPercent === undefined || isNaN(remainingPercent))
        return null
    var v = Math.round(remainingPercent)
    if (v < 0) v = 0
    if (v > 100) v = 100
    return v
}

// QML `color` values are QVariant/QColor wrappers. Passing those wrappers
// straight to CanvasRenderingContext2D.strokeStyle can fall back to the
// Canvas default (black) after a repaint on some Qt/Plasma combinations.
// Serialize the colour to an unambiguous CSS value before every paint.
function canvasColor(color) {
    if (!color)
        return "rgba(0,0,0,0)"

    function byte(channel) {
        return Math.round(Math.max(0, Math.min(1, Number(channel))) * 255)
    }

    var alpha = color.a === undefined ? 1 : Number(color.a)
    alpha = Math.max(0, Math.min(1, isNaN(alpha) ? 1 : alpha))
    return "rgba(" + byte(color.r) + "," + byte(color.g) + ","
        + byte(color.b) + "," + alpha + ")"
}

// ── Brand colour readability (PLAN §6.2) ────────────────────────────────
// Pure W3C contrast maths — framework-free so they can live here and be unit
// tested, and called from QML without instantiating a QtObject.
//
//   brandForeground(brand, background)
//     → brand if it passes WCAG-AA-for-large-text (3:1) on `background`,
//       else null (QML caller falls back to its theme text colour).
//
// Brand colour is a SIGNAL (icon/dot/ring/bar) and may be used as a foreground
// ONLY when it contrasts; otherwise text stays in the theme colour.

function _channel(v) {
    return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
}

function relativeLuminance(c) {
    if (!c) return 0
    return 0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b)
}

function contrastRatio(c1, c2) {
    var l1 = relativeLuminance(c1)
    var l2 = relativeLuminance(c2)
    var lighter = Math.max(l1, l2)
    var darker = Math.min(l1, l2)
    return (lighter + 0.05) / (darker + 0.05)
}

function brandReadable(brand, background) {
    if (!brand || !background) return false
    return contrastRatio(brand, background) >= 3.0
}

// Returns the brand colour if it is readable as a foreground on `background`;
// otherwise returns null so the caller can fall back to its theme text colour
// (keeps identity in meters/icons regardless).
function brandForeground(brand, background) {
    return brandReadable(brand, background) ? brand : null
}

// ASCII-family meter. styles: blocks|ascii (█░), hash (#-), dots (●○),
// braille (⣿⣀). pct < 0 renders a no-data placeholder. `cells` is the total
// width; `remainingPercent` is the remaining fraction (0..100). ARQ-07: the
// config used to offer hash/dots/braille as choices but the renderer always
// drew blocks — this honours the chosen style.
function asciiMeter(style, cells, remainingPercent) {
    if (remainingPercent === null || remainingPercent === undefined
        || isNaN(remainingPercent) || remainingPercent < 0)
        return "[—]"
    var n = Math.max(1, Math.round(cells || 8))
    var f = Math.round(n * Math.max(0, Math.min(100, remainingPercent)) / 100)
    var glyphs = { hash: ["#", "-"], dots: ["●", "○"], braille: ["⣿", "⣀"] }
    var g = glyphs[style] || ["█", "░"]
    var s = "["
    for (var i = 0; i < n; ++i) s += (i < f) ? g[0] : g[1]
    return s + "]"
}
