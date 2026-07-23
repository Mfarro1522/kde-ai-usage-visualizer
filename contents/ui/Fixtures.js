// Development-only fixtures for the AI Usage UI.
//
// These objects mimic the shape of the C++ Provider / UsageLimit gadgets
// (see src/provider.h and UsageUiModel.js) but as plain JS. They exist so the
// popup / panel / config can be designed and screenshot-tested against every
// quota state WITHOUT needing real network responses or credentials.
//
// IMPORTANT — keep this OUT of production behavior:
//   This file is guarded behind a `cfg.debug_fixtures` flag (default false)
//   which Phase 0 wires into main.xml. It is only ever read when an explicit
//   dev toggle is on, so shipped installs never see fake numbers. See the
//   Phase 0 acceptance criteria in PLAN_REDISENO_UI_KDE.md.
//
// lastUpdated values are computed relative to "now" at call time via the
// ageSeconds helpers, so screenshots stay stable regardless of when they run.

.pragma library

var STATE_LOADING = 0
var STATE_ACTIVE = 1
var STATE_ERROR = 2
var STATE_UNAVAILABLE = 3

function _limit(label, used, total, unit, resetDescription) {
    var used_ = (used === undefined) ? 0 : used
    var total_ = (total === undefined) ? 1 : total
    var pct = total_ > 0 ? (used_ / total_) * 100 : 0
    return {
        label: label || "",
        used: used_,
        total: total_,
        unit: unit || "",
        resetDescription: resetDescription || "",
        percent: pct,
        remainingPercent: 100 - pct
    }
}

function _provider(opts) {
    opts = opts || {}
    var state = (opts.state === undefined) ? STATE_ACTIVE : opts.state
    var available = (opts.available === undefined) ? (state !== STATE_UNAVAILABLE) : opts.available
    var hasData = opts.limits && opts.limits.length > 0
    var ts = null
    if (opts.ageSeconds !== undefined && opts.ageSeconds !== null) {
        ts = new Date(Date.now() - opts.ageSeconds * 1000)
    } else if (hasData) {
        ts = new Date(Date.now() - 5 * 60 * 1000) // 5m ago by default
    }
    return {
        name: opts.name || "Provider",
        displayName: opts.name || "Provider",
        brandIconPath: opts.brandIconPath || "",
        accentColor: opts.accentColor || "#7A69DB",
        authHint: opts.authHint || "",
        state: state,
        stateInt: function () { return state },
        available: available,
        enabled: (opts.enabled === undefined) ? true : opts.enabled,
        statusMessage: opts.statusMessage || "",
        lastUpdated: ts,
        limits: opts.limits || []
    }
}

// ── The Phase 0 state matrix (PLAN_REDISENO_UI_KDE.md §9 Fase 0 item 1) ──

// Active provider with two windows; the weekly one is the tightest (53%).
function activeTwoLimits() {
    return _provider({
        name: "Z.ai",
        accentColor: "#7A69DB",
        authHint: "api_key",
        state: STATE_ACTIVE,
        limits: [
            _limit("5h", 4, 5, "hours", "resets in 4 h 55 min"),
            _limit("Weekly", 47, 100, "%", "resets in 1 d 20 h")
        ],
        ageSeconds: 90
    })
}

// Active provider with a single window at a healthy level.
function activeOneLimit() {
    return _provider({
        name: "MiniMax",
        accentColor: "#E85A6A",
        authHint: "api_key",
        state: STATE_ACTIVE,
        limits: [_limit("Monthly", 30, 100, "%", "resets in 12 d")],
        ageSeconds: 120
    })
}

// Loading with NO cached data — the popup must show a placeholder, never a
// misleading 0% / 100%.
function loadingNoCache() {
    return _provider({
        name: "Codex",
        accentColor: "#10A37F",
        authHint: "cli_local",
        state: STATE_LOADING,
        limits: [],
        ageSeconds: null
    })
}

// Loading but we DO have a cache to display meanwhile (keep last good value).
function loadingWithCache() {
    return _provider({
        name: "Claude",
        accentColor: "#D97757",
        authHint: "cli_local",
        state: STATE_LOADING,
        limits: [_limit("Daily", 12, 100, "%", "resets in 9 h")],
        ageSeconds: 600
    })
}

// Error but cached data is still available — show value + a soft warning.
function errorWithCache() {
    return _provider({
        name: "Antigravity",
        accentColor: "#FF6E33",
        authHint: "cli_local",
        state: STATE_ERROR,
        statusMessage: "Could not reach service",
        limits: [_limit("Weekly", 8, 100, "%", "resets in 3 d")],
        ageSeconds: 7200
    })
}

// Error with no data at all — recovery state.
function errorNoData() {
    return _provider({
        name: "Codex",
        accentColor: "#10A37F",
        authHint: "cli_local",
        state: STATE_ERROR,
        statusMessage: "Sign in with `codex login`",
        limits: [],
        ageSeconds: null
    })
}

// Unavailable (CLI not installed / not signed in — non-fatal).
function unavailable() {
    return _provider({
        name: "OpenCode",
        accentColor: "#3B82F6",
        authHint: "service_local",
        state: STATE_UNAVAILABLE,
        available: false,
        statusMessage: "CLI not installed",
        limits: [],
        ageSeconds: null
    })
}

// The full roster used for popup layout testing at 1 / 3 / 6 providers.
function rosterSix() {
    return [
        activeTwoLimits(),
        activeOneLimit(),
        loadingWithCache(),
        errorWithCache(),
        unavailable(),
        _provider({
            name: "Codex",
            accentColor: "#10A37F",
            authHint: "cli_local",
            state: STATE_ACTIVE,
            limits: [_limit("Daily", 1, 100, "%", "resets in 30 min")], // critical <15
            ageSeconds: 45
        })
    ]
}

function empty() {
    return []
}
