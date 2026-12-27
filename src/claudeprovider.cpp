#include "claudeprovider.h"
#include "quoparsers.h"
#include "util.h"

#include <QCoreApplication>
#include <QRegularExpression>
#include <QDebug>
#include <QDate>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTime>

namespace {

/// How recent ~/.claude.json's cached utilization must be for us to skip the
/// PTY probe entirely. While a Claude Code session is open the file is
/// rewritten continuously, so in normal use the probe never runs.
constexpr qint64 kCacheFreshMs = 10 * 60 * 1000;

/// Hard floor between two PTY probes. The probe costs a full Claude Code
/// process; running it on the widget's 60 s refresh tick was ~60 process
/// spawns per hour inside plasmashell.
constexpr qint64 kProbeCooldownMs = 15 * 60 * 1000;

/// Overall budget for one probe. The happy path is ~5-8 s.
constexpr int kProbeTimeoutMs = 20000;

/// The TUI is considered "settled" after this much silence…
constexpr int kSettleQuietMs = 1500;
/// …but /status is sent no later than this after the first byte, because the
/// welcome screen animates and could otherwise reset the quiet window forever.
constexpr qint64 kSettleDeadlineMs = 6000;

/// Guard against a TUI that keeps re-showing the trust/onboarding prompt.
constexpr int kMaxTrustRetries = 3;

/// Cap on retained TUI output (memory guard).
constexpr int kMaxBufferChars = 512 * 1024;

const QRegularExpression &ansiRx() {
    static const QRegularExpression rx(
        QStringLiteral(R"(\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~]))"));
    return rx;
}

QString usageCachePath() {
    return QDir::homePath() + QStringLiteral("/.claude.json");
}

} // namespace

ClaudeProvider::ClaudeProvider(QObject *parent)
    : Provider(QStringLiteral("Claude"), parent)
{
    m_accent = QColor("#D97757");
    m_debounce.setSingleShot(true);
    connect(&m_debounce, &QTimer::timeout, this, &ClaudeProvider::sendStatus);
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        fail(tr("Claude CLI timed out"));
    });
    recheckAvailability();
}

ClaudeProvider::~ClaudeProvider() {
    cleanup();
}

void ClaudeProvider::recheckAvailability() {
    const QString bin = findExecutableExtra(QStringLiteral("claude"));
    setAvailable(!bin.isEmpty());
    if (bin.isEmpty()) {
        setState(ProviderState::Unavailable);
        setStatusMessage(tr("Install Claude Code CLI to enable"));
    } else if (limits().isEmpty()) {
        setStatusMessage(tr("CLI found — will read local usage data"));
    }
}

UsageSnapshot ClaudeProvider::readUsageCache() const {
    QFile f(usageCachePath());
    if (!f.open(QIODevice::ReadOnly))
        return {};

    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return {};

    return QuoParsers::parseClaudeUsageCache(
        doc.object().value(QStringLiteral("cachedUsageUtilization")).toObject());
}

void ClaudeProvider::refresh() {
    const qint64 now = QDateTime::currentMSecsSinceEpoch();

    if (m_fetching) {
        // A probe whose timers were frozen by suspend can hold m_fetching high
        // forever, and every later refresh() would bounce off this guard. Give
        // it twice the timeout on the wall clock, then tear it down.
        if (m_lastProbeAtMs > 0 && now >= m_lastProbeAtMs
            && now - m_lastProbeAtMs < 2 * kProbeTimeoutMs)
            return;
        qWarning() << "ClaudeProvider: discarding probe stuck since" << m_lastProbeAtMs;
        m_timeout.stop();
        m_debounce.stop();
        cleanup();
        m_fetching = false;
    }

    recheckAvailability();
    if (!isAvailable()) {
        setState(ProviderState::Unavailable);
        return;
    }

    // ── Path 1: the local utilization cache ────────────────────────────────
    const UsageSnapshot cached = readUsageCache();
    const bool haveCached = !cached.limits.isEmpty();
    if (haveCached) {
        // Publish it even when old: a dated reading is what the popup's
        // freshness/stale indicator is for, and it beats an empty widget.
        // Re-publishing an unchanged reading would rewrite the on-disk cache
        // and re-render the panel on every tick, so only push real updates.
        if (cached.timestamp != lastUpdated())
            setSnapshot(cached);
        const qint64 ageMs = cached.timestamp.msecsTo(QDateTime::currentDateTime());
        if (ageMs >= 0 && ageMs < kCacheFreshMs)
            return;
    }

    // ── Path 2: the PTY probe, rate-limited ────────────────────────────────
    if (m_lastProbeAtMs > 0 && now >= m_lastProbeAtMs
        && now - m_lastProbeAtMs < kProbeCooldownMs) {
        if (!haveCached && limits().isEmpty())
            setStatusMessage(tr("Waiting for Claude Code usage data"));
        return;
    }

    const QString bin = findExecutableExtra(QStringLiteral("claude"));
    if (bin.isEmpty()) {
        setState(ProviderState::Unavailable);
        return;
    }
    m_lastProbeAtMs = now;
    startProbe(bin);
}

void ClaudeProvider::startProbe(const QString &bin) {
    m_fetching = true;
    m_statusSent = false;
    m_arrowsSent = 0;
    m_parseAttempts = 0;
    m_trustRetries = 0;
    m_firstDataAtMs = 0;
    m_stripped.clear();
    m_pendingEscape.clear();
    m_debounce.stop();
    m_timeout.stop();
    cleanup();
    // Only advertise Loading when there is nothing to show: with cached data on
    // screen a background probe must not flip the panel into a spinner.
    if (limits().isEmpty())
        setState(ProviderState::Loading);
    m_timeout.start(kProbeTimeoutMs);

    m_session = new PtySession(this);
    connect(m_session, &PtySession::dataRead, this, &ClaudeProvider::onPtyData);
    connect(m_session, &PtySession::processExited, this, &ClaudeProvider::onProcessExited);

    if (!m_session->start(bin, {}))
        fail(tr("Could not open PTY for claude"));
}

void ClaudeProvider::appendStripped(const QString &chunk) {
    m_pendingEscape += chunk;
    m_pendingEscape.remove(ansiRx());

    // A chunk can end mid-escape ("\x1B[3" + "1m"). Hold back a short tail that
    // starts with ESC so the next chunk can complete — and remove it from the
    // searchable text so a partial sequence never matches a keyword.
    const int esc = m_pendingEscape.lastIndexOf(QLatin1Char('\x1B'));
    if (esc >= 0 && m_pendingEscape.size() - esc < 16) {
        m_stripped += QStringView(m_pendingEscape).left(esc);
        m_pendingEscape = m_pendingEscape.mid(esc);
    } else {
        m_stripped += m_pendingEscape;
        m_pendingEscape.clear();
    }
}

void ClaudeProvider::onPtyData(const QByteArray &data) {
    if (!m_session) return;
    appendStripped(QString::fromUtf8(data));

    // Guard: if output grows unbounded, abort (prevents memory exhaustion if
    // the TUI never reaches the expected state).
    if (m_stripped.size() > kMaxBufferChars) {
        fail(tr("Claude output exceeded buffer limit"));
        return;
    }

    if (!m_statusSent) {
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        if (m_firstDataAtMs == 0)
            m_firstDataAtMs = now;
        // Prefer a quiet gap, but never let the animated welcome screen push
        // /status past the deadline — that was the source of the recurring
        // "Claude CLI timed out" cycles.
        if (now - m_firstDataAtMs >= kSettleDeadlineMs) {
            m_debounce.stop();
            sendStatus();
        } else {
            m_debounce.start(kSettleQuietMs);
        }
        return;
    }

    if (m_arrowsSent == 0 && m_stripped.contains(QLatin1String("Config"))
        && m_stripped.contains(QLatin1String("Usage"))) {
        m_session->write("\x1b[C");
        m_arrowsSent = 1;
        return;
    }
    if (m_arrowsSent == 1 && m_stripped.contains(QLatin1String("Auto-compact"))) {
        m_session->write("\x1b[C");
        m_arrowsSent = 2;
        return;
    }
    if (m_arrowsSent >= 1 || m_stripped.contains(QLatin1String("% used"))
        || m_stripped.contains(QLatin1String("Current session"))) {
        m_parseAttempts++;
        // Guard: too many parse attempts without success → abort
        if (m_parseAttempts > 20) {
            fail(tr("Claude output did not match expected format"));
            return;
        }
        parseOutput();
    }
}

void ClaudeProvider::sendStatus() {
    if (!m_session || m_statusSent) return;

    // Onboarding / folder-trust screens swallow the first Enter. Retry a
    // bounded number of times, then send /status regardless: an unbounded
    // retry loop here just burns the probe's whole timeout budget.
    if (m_trustRetries < kMaxTrustRetries
        && (m_stripped.contains(QLatin1String("Darkmode"))
            || m_stripped.contains(QLatin1String("trust")))) {
        ++m_trustRetries;
        m_stripped.clear();
        m_pendingEscape.clear();
        m_session->write("\r");
        m_debounce.start(3000);
        return;
    }

    m_session->write("/status\r");
    m_statusSent = true;
}

void ClaudeProvider::onProcessExited(int) {
    m_debounce.stop();
    m_timeout.stop();
    if (m_fetching && state() == ProviderState::Loading)
        // Trusting a folder is the user's decision, so we only explain it.
        fail(m_stripped.contains(QLatin1String("trusted"))
                 ? tr("Run `claude` once in your home folder and trust it")
                 : tr("Claude exited before usage data"));
    cleanup();
    m_fetching = false;
}

void ClaudeProvider::cleanup() {
    if (m_session) {
        PtySession *s = m_session;
        m_session = nullptr;
        s->close();
        s->deleteLater();
    }
}

void ClaudeProvider::parseOutput() {
    // Flexible: "Current session ... 42% used" etc.
    static const QRegularExpression usageRx(
        QStringLiteral(R"((Current\s*session|Current\s*week[^\n%]{0,40}|Extra\s*usage)[^\d]{0,40}(\d{1,3})\s*%\s*used)"),
        QRegularExpression::CaseInsensitiveOption);

    UsageSnapshot snap;
    snap.timestamp = QDateTime::currentDateTime();
    auto it = usageRx.globalMatch(m_stripped);
    while (it.hasNext()) {
        auto m = it.next();
        QString raw = m.captured(1);
        UsageLimit lim;
        lim.used = m.captured(2).toDouble();
        lim.total = 100.0;
        lim.unit = QStringLiteral("%");
        if (raw.contains(QLatin1String("session"), Qt::CaseInsensitive))
            lim.label = QStringLiteral("Session");
        else if (raw.contains(QLatin1String("Sonnet"), Qt::CaseInsensitive))
            lim.label = QStringLiteral("Weekly (Sonnet)");
        else if (raw.contains(QLatin1String("week"), Qt::CaseInsensitive))
            lim.label = QStringLiteral("Weekly");
        else if (raw.contains(QLatin1String("Extra"), Qt::CaseInsensitive))
            lim.label = QStringLiteral("Extra");
        else
            lim.label = raw.simplified();
        snap.limits.append(lim);
    }

    if (snap.limits.isEmpty())
        return; // keep waiting

    setSnapshot(snap);
    m_timeout.stop();
    QTimer::singleShot(0, this, [this]() {
        cleanup();
        m_fetching = false;
    });
}

void ClaudeProvider::fail(const QString &msg) {
    qWarning() << "ClaudeProvider:" << msg;
    setStatusMessage(msg);
    // A failed probe is not an error state while we are showing a real reading
    // from the local cache — the panel would flash a red dot every cycle for
    // data that is perfectly good. Age is already communicated as "stale".
    setState(limits().isEmpty() ? ProviderState::Error : ProviderState::Active);
    m_timeout.stop();
    m_debounce.stop();
    cleanup();
    m_fetching = false;
}

void ClaudeProvider::forceAbort() {
    Provider::forceAbort();
    fail(tr("Claude CLI probe aborted (stuck after suspend)"));
}
