#pragma once

#include "provider.h"
#include "ptysession.h"
#include <QTimer>
#include <QString>

/// Anthropic Claude Code.
///
/// Two data paths, cheapest first:
///   1. ~/.claude.json → `cachedUsageUtilization`, the rate-limit response the
///      last Claude Code session received. A JSON parse, no subprocess.
///   2. A PTY probe that starts the `claude` TUI and drives it to /status.
///      This spawns a full Claude Code process (hundreds of MB) *inside
///      plasmashell*, so it only runs when path 1 has nothing recent, and never
///      more often than kProbeCooldownMs.
class ClaudeProvider : public Provider {
    Q_OBJECT
public:
    explicit ClaudeProvider(QObject *parent = nullptr);
    ~ClaudeProvider() override;

    void refresh() override;
    void recheckAvailability() override;
    void forceAbort() override;
    QString authHint() const override { return QStringLiteral("Uses local Claude Code CLI session"); }

private slots:
    void onPtyData(const QByteArray &data);
    void onProcessExited(int code);
    void sendStatus();

private:
    /// Read + parse ~/.claude.json's utilization cache. Empty limits when the
    /// file is missing, unparseable, or written by a Claude Code too old to
    /// keep that key.
    UsageSnapshot readUsageCache() const;
    void startProbe(const QString &bin);
    /// Append a PTY chunk to m_stripped with ANSI escapes removed. Strips only
    /// the new bytes (the old code re-scanned the whole buffer per chunk, which
    /// is quadratic on plasmashell's GUI thread).
    void appendStripped(const QString &chunk);
    void cleanup();
    void parseOutput();
    void fail(const QString &msg);

    PtySession *m_session = nullptr;
    QTimer m_debounce;
    QTimer m_timeout;
    /// ANSI-free view of everything the TUI has printed this cycle.
    QString m_stripped;
    /// Trailing bytes held back because they may be a half-received escape.
    QString m_pendingEscape;
    bool m_fetching = false;
    bool m_statusSent = false;
    int m_arrowsSent = 0;
    int m_parseAttempts = 0;
    int m_trustRetries = 0;
    /// Wall clock of the first byte of this cycle — bounds how long the
    /// "wait for the TUI to go quiet" heuristic may delay /status.
    qint64 m_firstDataAtMs = 0;
    /// Wall clock of the last PTY probe, for the cooldown.
    qint64 m_lastProbeAtMs = 0;
};
