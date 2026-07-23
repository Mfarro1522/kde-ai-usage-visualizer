# UI state matrix & screenshot checklist

Phase 0 reference for the AI Usage Visualizer redesign
(`PLAN_REDISENO_UI_KDE.md` §9 Fase 0). The fixtures in
`contents/ui/Fixtures.js` materialize every state below; enable them by
setting `debug_fixtures=true` in the plasmoid config, then iterate.

## 1. Provider states (Fixtures.js → `contents/ui/Fixtures.js`)

| Fixture helper            | State        | Data | Meaning                                  |
|---------------------------|--------------|------|------------------------------------------|
| `activeTwoLimits()`       | Active       | 2    | Healthy; weekly window is tightest (53%) |
| `activeOneLimit()`        | Active       | 1    | Healthy, single window                   |
| `loadingNoCache()`        | Loading      | 0    | First run / cleared — show placeholder   |
| `loadingWithCache()`      | Loading      | 1    | Refreshing, keep last good value         |
| `errorWithCache()`        | Error        | 1    | Fetch failed, cache still valid          |
| `errorNoData()`           | Error        | 0    | Recovery state, needs user action        |
| `unavailable()`           | Unavailable  | 0    | CLI missing / not signed in (non-fatal)  |
| `rosterSix()`             | mixed        | —    | Full 6-provider roster for layout tests  |
| `empty()`                 | —            | 0    | Zero providers enabled                   |

The UI model derives health buckets from these via
`UsageUiModel.providerHealth()`:
`active | loading | stale | error | unavailable | empty`.

## 2. Aggregate states (popup header / critical summary)

Build a roster to trigger each aggregate and capture the popup header +
critical-limit summary:

| Roster composition                      | Expected header            | Critical summary |
|-----------------------------------------|----------------------------|------------------|
| 3× active, fresh                        | "N providers · synced now" | tightest window  |
| 2× active + 1× loading-with-cache       | "syncing…"                 | tightest + spinner |
| 2× active + 1× error-with-cache         | "partial · 1 failed"       | tightest + warn  |
| 1× error-no-data only                   | "refresh failed"           | empty state      |
| 1× active 8h ago                        | "stale (8h ago)"           | tightest + stale |
| 0 enabled                               | "no providers"             | configure CTA    |

## 3. Screenshot matrix (record at 1, 3, 6 providers)

Repeat each row for the roster sizes 1 / 3 / 6. This is the reference set the
redesign will be compared against.

### Compact representation (panel)

- [ ] Panel top, height 24 / 32 / 40 / 48 / 64 units — bar style
- [ ] Panel bottom, same heights — circle style
- [ ] Panel left (vertical), narrow — icon-only fallback
- [ ] Scale 100% / 125% / 150% / 200%
- [ ] Large / very-large font
- [ ] Long provider name (tooltip must not clip)

### Popup (full representation)

- [ ] Breeze Light
- [ ] Breeze Dark
- [ ] Translucent ("liquid glass") theme
- [ ] Opaque theme
- [ ] High contrast
- [ ] System accent: very light / very dark / saturated / monochrome

### Remaining percentages to cover

`0, 1, 15, 40, 53, 99, 100` — confirm severity buckets
(`severity()` in `UsageUiModel.js`): critical <15, attention 15–40, normal >40.

## 4. Reproduction recipe

```sh
# Build & install locally (repo script), then toggle dev fixtures:
kwriteconfig6 --file plasma-org.kde.plasma.desktop-appletsrc \
  --group Containments --group 1 --group Applets --group <id> \
  --group Configuration --group general \
  --key debug_fixtures true
# Restart the plasmoid (avoid restarting all of Plasma as a first resort):
qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.refresh
```

> `plasmoidviewer -a io.github.mfarro1522.aiusage --location=floating
> --formfactor=planar` is the Plasma-recommended way to iterate on a floating
> widget without touching the real panel.
