#pragma once

/// @file quoparsers.h
///
/// Pure, side-effect-free parsers for the JSON/JSON-RPC responses of the
/// non-HTTP providers (Codex JSON-RPC, Antigravity quota/user-status,
/// OpenCode subscription). Extracted from the provider classes so they can be
/// unit-tested directly without spinning up a QProcess or QNetworkAccessManager.
///
/// Contract: each parser returns a UsageSnapshot whose `limits` may be empty
/// when the payload carries no usable data. Callers (the providers) decide
/// whether an empty result is a hard failure (`fail(...)`) or a soft status —
/// exactly the same logic they had when the parsing was inline.

#include "provider.h"

#include <QJsonObject>
#include <QString>

namespace QuoParsers {

/// Parse the `result` object of a Codex `account/rateLimits/read` response.
/// Returns primary (Session) + secondary (Weekly) windows when present; empty
/// otherwise. `result` is the value of the top-level `"result"` key.
UsageSnapshot parseCodexRateLimits(const QJsonObject &result);

/// Parse an Antigravity `RetrieveUserQuotaSummary` response. Returns one limit
/// per (group × bucket) with labels like "Gemini · 5h". Empty on no groups.
UsageSnapshot parseAgyQuotaSummary(const QJsonObject &root);

/// Parse an Antigravity `GetUserStatus` response. Returns one limit per model
/// config, curated down to Claude/Pro/Flash when those keywords are present.
UsageSnapshot parseAgyUserStatus(const QJsonObject &root);

/// Parse an OpenCode subscription response, tolerating both well-formed JSON
/// and JS-serialized text (regex fallback). Extracts `rollingUsage` (5h) and
/// `weeklyUsage` windows.
UsageSnapshot parseOpenCodeSubscription(const QString &text);

/// Parse the `cachedUsageUtilization` object Claude Code persists in
/// ~/.claude.json after every rate-limit fetch. `cached` is that object, i.e.
/// `{ fetchedAtMs, accountUuid, utilization: { limits: [...], five_hour, ... } }`.
///
/// The returned snapshot's `timestamp` is `fetchedAtMs` — NOT "now" — because
/// this is a cache written by whichever Claude Code session ran last: the UI
/// must be able to tell the user how old the reading really is. An entry
/// without a usable `fetchedAtMs` yields an empty snapshot, so the caller
/// cannot accidentally present undated data as current.
UsageSnapshot parseClaudeUsageCache(const QJsonObject &cached);

} // namespace QuoParsers
