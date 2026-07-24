#include "claudeprovider.h"
#include "util.h"

#include <QRegularExpression>
#include <QDebug>
#include <QDate>
#include <QTime>

ClaudeProvider::ClaudeProvider(QObject *parent)
    : Provider(QStringLiteral("Claude"), parent)
{
    m_accent = QColor("#D97757");
    m_debounce.setSingleShot(true);
    connect(&m_debounce, &QTimer::timeout, this, &ClaudeProvider::sendStatus);
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        fail(QStringLiteral("Claude CLI timed out"));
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
        setStatusMessage(QStringLiteral("Install Claude Code CLI to enable"));
    } else {
        setStatusMessage(QStringLiteral("CLI found — will probe /status"));
    }
}

void ClaudeProvider::refresh() {
    if (m_fetching) return;
    recheckAvailability();
    if (!isAvailable()) {
        setState(ProviderState::Unavailable);
        return;
    }

    const QString bin = findExecutableExtra(QStringLiteral("claude"));
    m_fetching = true;
    m_statusSent = false;
    m_arrowsSent = 0;
    m_parseAttempts = 0;
    m_buffer.clear();
    m_debounce.stop();
    m_timeout.stop();
    cleanup();
    setState(ProviderState::Loading);
    m_timeout.start(30000);

    m_session = new PtySession(this);
    connect(m_session, &PtySession::dataRead, this, &ClaudeProvider::onPtyData);
    connect(m_session, &PtySession::processExited, this, &ClaudeProvider::onProcessExited);

    if (!m_session->start(bin, {})) {
        fail(QStringLiteral("Could not open PTY for claude"));
    }
}

void ClaudeProvider::onPtyData(const QByteArray &data) {
    if (!m_session) return;
    m_buffer.append(QString::fromUtf8(data));

    // Guard: if buffer grows unbounded, abort (prevents memory exhaustion
    // if the TUI never reaches the expected state).
    if (m_buffer.size() > 512 * 1024) {
        fail(QStringLiteral("Claude output exceeded buffer limit"));
        return;
    }

    if (!m_statusSent) {
        m_debounce.start(1500);
        return;
    }

    static QRegularExpression ansiRx(QStringLiteral(R"(\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~]))"));
    QString stripped = m_buffer;
    stripped.remove(ansiRx);

    if (m_arrowsSent == 0 && stripped.contains(QLatin1String("Config"))
        && stripped.contains(QLatin1String("Usage"))) {
        m_session->write("\x1b[C");
        m_arrowsSent = 1;
        return;
    }
    if (m_arrowsSent == 1 && stripped.contains(QLatin1String("Auto-compact"))) {
        m_session->write("\x1b[C");
        m_arrowsSent = 2;
        return;
    }
    if (m_arrowsSent >= 1 || stripped.contains(QLatin1String("% used"))
        || stripped.contains(QLatin1String("Current session"))) {
        m_parseAttempts++;
        // Guard: too many parse attempts without success → abort
        if (m_parseAttempts > 20) {
            fail(QStringLiteral("Claude output did not match expected format"));
            return;
        }
        parseOutput(m_buffer);
    }
}

void ClaudeProvider::sendStatus() {
    if (!m_session || m_statusSent) return;
    static QRegularExpression ansiRx(QStringLiteral(R"(\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~]))"));
    QString stripped = m_buffer;
    stripped.remove(ansiRx);

    if (stripped.contains(QLatin1String("Darkmode")) || stripped.contains(QLatin1String("trust"))) {
        m_buffer.clear();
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
        fail(QStringLiteral("Claude exited before usage data"));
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

void ClaudeProvider::parseOutput(const QString &output) {
    static QRegularExpression ansiRx(QStringLiteral(R"(\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~]))"));
    QString clean = output;
    clean.remove(ansiRx);

    // Flexible: "Current session ... 42% used" etc.
    static QRegularExpression usageRx(
        QStringLiteral(R"((Current\s*session|Current\s*week[^\n%]{0,40}|Extra\s*usage)[^\d]{0,40}(\d{1,3})\s*%\s*used)"),
        QRegularExpression::CaseInsensitiveOption);

    UsageSnapshot snap;
    snap.timestamp = QDateTime::currentDateTime();
    auto it = usageRx.globalMatch(clean);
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
    setState(ProviderState::Error);
    m_timeout.stop();
    m_debounce.stop();
    cleanup();
    m_fetching = false;
}

void ClaudeProvider::forceAbort() {
    Provider::forceAbort();
    fail(QStringLiteral("Claude CLI probe aborted (stuck after suspend)"));
}
