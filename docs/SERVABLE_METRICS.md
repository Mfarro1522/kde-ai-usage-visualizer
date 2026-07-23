# Servable metrics — what this plasmoid actually shows

Decision: **percent (%) is the canonical metric**. Tokens and monetary cost
are not servable today and will not be faked.

## What providers really return

All six HTTP/CLI providers in `src/` (`Z.ai`, `MiniMax`, `Codex`, `Claude`,
`Antigravity`, `OpenCode`) parse wildly different JSON shapes and CLI session
files, but after `src/provider.cpp` normalises them the UI contract is always:

```
UsageLimit {
  label: string          // window name, e.g. "Weekly", "5h", "Monthly"
  used / total: double   // raw numbers when available, otherwise derived
  percent: double        // used/total*100 when total>0, else 0 (invalid)
  remainingPercent: 100 - percent
  resetDescription: ""   // human-readable reset when the upstream tells us
}
```

No provider exposes:
- cumulative tokens (prompt / completion) in a comparable way,
- dollar cost,
- plan name / email in a contract we can trust.

Some endpoints expose `used_tokens` for one window but not others; even when
they do, the reset semantics differ, the units differ and continuity across
resets is not defined. Showing a cross-provider "8.2M tokens · $61.40" line
would be a lie that silently becomes wrong when one provider rotates its
counter.

## Decision (Phase 9 scope cut)

- The panel and popup surface **remainingPercent** only.
- The tooltip / limit rows optionally surface `resetDescription` when the
  upstream exposes it.
- **No cost / no tokens** in the popup until a provider actually ships a
  comparable, billable metric with well-defined reset semantics and retention.
  When that happens, add it as a new `Q_PROPERTY` on `UsageLimit` (e.g.
  `tokensUsed`) behind a feature flag, never as a string-glued mock.

## If history lands later (Phase 9 again)

A future history feature must:

1. snapshot `{ provider, window, remainingPercent, timestamp }` — never `cost`;
2. label the chart "Quota remaining history" and mark resets as
   discontinuities;
3. store only non-sensitive doubles + timestamps, downsample over time, allow
   purge / disable;
4. not claim tokens or dollars.

The current caching (`~/.local/share/aiusage/cache/*.json`, 0600) already
persists the last good snapshot per provider. A history extension can sit on
top of it.
