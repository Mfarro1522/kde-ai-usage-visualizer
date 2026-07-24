#include "codexprovider.h"
#include "util.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QJsonArray>
#include <QDebug>
#include <QDir>
#include <QPointer>

namespace {
constexpr qint64 kCodexRequestTimeoutMs = 10000;
constexpr qint64 kCodexShutdownGraceMs = 2000;
}

CodexProvider::CodexProvider(QObject *parent)
    : Provider(QStringLiteral("Codex"), parent)
{
    m_accent = QColor("#10A37F");
    m_timeout.setSingleShot(true);
    m_timeout.setInterval(kCodexRequestTimeoutMs);
    connect(&m_timeout, &QTimer::timeout, this, &CodexProvider::onTimeout);
    recheckAvailability();
}

CodexProvider::~CodexProvider() {
    if (m_proc) {
        m_proc->kill();
        m_proc->waitForFinished(1000);
        m_proc = nullptr;
    }
}

void CodexProvider::recheckAvailability() {
    const QString bin = findExecutableExtra(QStringLiteral("codex"));
    const QString auth = QDir::homePath() + QStringLiteral("/.codex/auth.json");

    if (bin.isEmpty()) {
        // No CLI on PATH / safe extra dirs → provider can't run at all.
        setAvailable(false);
        setState(ProviderState::Unavailable);
        setStatusMessage(QStringLiteral("Install Codex CLI to enable"));
        return;
    }

    // CLI present. It may still need `codex login` to populate auth.json,
    // but we surface that as a soft status rather than marking unavailable,
    // because some app-server flows authenticate without that file.
    setAvailable(true);
    if (!fileExists(auth))
        setStatusMessage(QStringLiteral("CLI found — sign in with `codex` if needed"));
    else
        setStatusMessage({});
}

void CodexProvider::refresh() {
    const QDateTime now = QDateTime::currentDateTime();

    // A successful RPC has already updated the visible snapshot before the
    // dedicated app-server process finishes shutting down. Do not start a new
    // process during that short Done phase: signals from the old process would
    // otherwise race with and fail the new request. If the process remained in
    // that phase across suspend, discard it after the shutdown grace period.
    if (m_phase == Phase::Done) {
        if (m_doneAt.isValid() && m_doneAt.msecsTo(now) >= kCodexShutdownGraceMs) {
            recoverStalledProcess(QStringLiteral("Codex CLI did not finish shutting down"));
        } else {
            return;
        }
    } else if (m_phase != Phase::Idle) {
        // QTimer timeouts are delayed while the desktop is suspended. Use a
        // wall-clock age as a second guard so a suspended app-server cannot
        // keep the registry busy forever after wake-up.
        if (!m_startedAt.isValid()
            || m_startedAt.msecsTo(now) < kCodexRequestTimeoutMs) {
            return;
        }
        recoverStalledProcess(QStringLiteral("Codex CLI request became stale after suspend"));
    }

    recheckAvailability();
    if (!isAvailable()) {
        setState(ProviderState::Unavailable);
        return;
    }

    m_buf.clear();
    m_phase = Phase::Init;
    m_startedAt = QDateTime::currentDateTime();
    m_doneAt = {};
    setState(ProviderState::Loading);
    m_timeout.start();

    m_proc = new QProcess(this);
    connect(m_proc, &QProcess::started, this, &CodexProvider::onStarted);
    connect(m_proc, &QProcess::readyReadStandardOutput, this, &CodexProvider::onReadyRead);
    connect(m_proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, &CodexProvider::onFinished);
    connect(m_proc, &QProcess::errorOccurred, this, &CodexProvider::onError);

    const QString bin = findExecutableExtra(QStringLiteral("codex"));
    m_proc->start(bin, {QStringLiteral("-s"), QStringLiteral("read-only"),
                        QStringLiteral("-a"), QStringLiteral("untrusted"),
                        QStringLiteral("app-server")});
}

void CodexProvider::onStarted() {
    if (sender() != m_proc)
        return;

    QJsonObject clientInfo{{QStringLiteral("name"), QStringLiteral("planfuel")},
                           {QStringLiteral("version"), QStringLiteral("0.3.0")}};
    QJsonObject params{{QStringLiteral("clientInfo"), clientInfo}};
    m_initId = m_nextId++;
    sendJson({{QStringLiteral("id"), m_initId},
              {QStringLiteral("method"), QStringLiteral("initialize")},
              {QStringLiteral("params"), params}});
}

void CodexProvider::onReadyRead() {
    if (!m_proc || sender() != m_proc)
        return;
    m_buf.append(m_proc->readAllStandardOutput());
    while (true) {
        int nl = m_buf.indexOf('\n');
        if (nl < 0) break;
        QByteArray line = m_buf.left(nl).trimmed();
        m_buf.remove(0, nl + 1);
        if (!line.isEmpty())
            handleLine(line);
    }
}

void CodexProvider::handleLine(const QByteArray &line) {
    QJsonParseError err;
    QJsonDocument doc = QJsonDocument::fromJson(line, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return;

    QJsonObject msg = doc.object();
    if (!msg.contains(QStringLiteral("id")))
        return;

    const int id = msg.value(QStringLiteral("id")).toInt();
    if (msg.contains(QStringLiteral("error"))) {
        const QString em = msg.value(QStringLiteral("error")).toObject()
                               .value(QStringLiteral("message")).toString();
        fail(em.isEmpty() ? QStringLiteral("Codex RPC error") : em);
        return;
    }

    if (!msg.contains(QStringLiteral("result")))
        return;

    if (id == m_initId) {
        sendJson({
            {QStringLiteral("method"), QStringLiteral("initialized")},
            {QStringLiteral("params"), QJsonObject{}},
        });
        m_limitsId = m_nextId++;
        m_phase = Phase::Fetching;
        sendJson({
            {QStringLiteral("id"), m_limitsId},
            {QStringLiteral("method"), QStringLiteral("account/rateLimits/read")},
            {QStringLiteral("params"), QJsonValue(QJsonValue::Null)},
        });
        return;
    }

    if (id == m_limitsId) {
        QJsonObject root = msg.value(QStringLiteral("result")).toObject();
        QJsonObject rate = root.value(QStringLiteral("rateLimits")).toObject();
        if (rate.isEmpty()) {
            const QJsonObject buckets =
                root.value(QStringLiteral("rateLimitsByLimitId")).toObject();
            rate = buckets.value(QStringLiteral("codex")).toObject();
            if (rate.isEmpty() && !buckets.isEmpty())
                rate = buckets.constBegin().value().toObject();
        }
        if (rate.isEmpty())
            rate = root; // some versions nest differently

        auto parseWin = [](const QString &fallbackLabel, const QJsonObject &win) {
            UsageLimit lim;
            const qint64 durationMins =
                qint64(win.value(QStringLiteral("windowDurationMins")).toDouble(
                    win.value(QStringLiteral("window_duration_mins")).toDouble()));
            if (durationMins == 300)
                lim.label = QStringLiteral("Session");
            else if (durationMins == 10080)
                lim.label = QStringLiteral("Weekly");
            else if (durationMins > 0 && durationMins % 60 == 0)
                lim.label = QStringLiteral("%1h").arg(durationMins / 60);
            else
                lim.label = fallbackLabel;

            lim.total = 100.0;
            lim.unit = QStringLiteral("%");
            if (win.isEmpty()) return lim;
            lim.used = win.value(QStringLiteral("usedPercent")).toDouble(
                win.value(QStringLiteral("used_percent")).toDouble());
            lim.resetDescription = win.value(QStringLiteral("resetDescription")).toString(
                win.value(QStringLiteral("reset_description")).toString());
            if (lim.resetDescription.isEmpty()) {
                const qint64 resetsAt =
                    qint64(win.value(QStringLiteral("resetsAt")).toDouble(
                        win.value(QStringLiteral("resets_at")).toDouble()));
                if (resetsAt > 0) {
                    lim.resetDescription = formatResetFromSecs(
                        QDateTime::currentSecsSinceEpoch() < resetsAt
                            ? resetsAt - QDateTime::currentSecsSinceEpoch()
                            : 0);
                }
            }
            return lim;
        };

        UsageSnapshot snap;
        snap.timestamp = QDateTime::currentDateTime();
        QJsonObject primary = rate.value(QStringLiteral("primary")).toObject();
        if (primary.isEmpty())
            primary = rate.value(QStringLiteral("primary_window")).toObject();
        QJsonObject secondary = rate.value(QStringLiteral("secondary")).toObject();
        if (secondary.isEmpty())
            secondary = rate.value(QStringLiteral("secondary_window")).toObject();

        if (!primary.isEmpty())
            snap.limits.append(parseWin(QStringLiteral("Session"), primary));
        if (!secondary.isEmpty())
            snap.limits.append(parseWin(QStringLiteral("Weekly"), secondary));

        if (snap.limits.isEmpty()) {
            fail(QStringLiteral("No rate limits in response"));
            return;
        }
        setSnapshot(snap);
        finishOk();
    }
}

void CodexProvider::sendJson(const QJsonObject &obj) {
    if (!m_proc) return;
    QByteArray data = QJsonDocument(obj).toJson(QJsonDocument::Compact);
    data.append('\n');
    m_proc->write(data);
}

void CodexProvider::finishOk() {
    m_timeout.stop();
    m_phase = Phase::Done;
    m_doneAt = QDateTime::currentDateTime();
    stopProcess();
}

void CodexProvider::fail(const QString &msg) {
    m_timeout.stop();
    qWarning() << "CodexProvider:" << msg;
    setStatusMessage(msg);
    setState(ProviderState::Error);
    m_phase = Phase::Done;
    m_doneAt = QDateTime::currentDateTime();
    stopProcess();
}

void CodexProvider::onFinished(int, QProcess::ExitStatus) {
    auto *finishedProcess = qobject_cast<QProcess *>(sender());
    if (!m_proc || finishedProcess != m_proc)
        return;

    m_timeout.stop();
    if (m_phase != Phase::Done && m_phase != Phase::Idle) {
        // Unexpected exit before we got data
        if (state() == ProviderState::Loading) {
            setStatusMessage(QStringLiteral("Codex CLI exited early — try `codex login`"));
            setState(ProviderState::Error);
        }
    }
    m_phase = Phase::Idle;
    m_startedAt = {};
    m_doneAt = {};
    m_proc->deleteLater();
    m_proc = nullptr;
}

void CodexProvider::onError(QProcess::ProcessError err) {
    auto *failedProcess = qobject_cast<QProcess *>(sender());
    if (!m_proc || failedProcess != m_proc)
        return;

    m_timeout.stop();
    if (m_phase == Phase::Done) return;
    fail(QStringLiteral("Failed to start codex CLI"));
    // FailedToStart does not guarantee a finished() signal, so release the
    // process here. Other errors finish through onFinished().
    if (err == QProcess::FailedToStart) {
        m_phase = Phase::Idle;
        m_startedAt = {};
        m_doneAt = {};
        m_proc->deleteLater();
        m_proc = nullptr;
    }
}

void CodexProvider::onTimeout() {
    if (m_phase == Phase::Idle || m_phase == Phase::Done)
        return;
    fail(QStringLiteral("Codex CLI timed out while loading usage"));
}

void CodexProvider::discardProcess() {
    if (!m_proc)
        return;

    // Clear the member before killing the old process. Any queued signal from
    // it then fails the sender() identity check and cannot affect a retry.
    QProcess *old = m_proc;
    m_proc = nullptr;
    if (old->state() != QProcess::NotRunning)
        old->kill();
    old->deleteLater();
}

void CodexProvider::recoverStalledProcess(const QString &reason) {
    qWarning() << "CodexProvider:" << reason;
    m_timeout.stop();
    discardProcess();
    m_phase = Phase::Idle;
    m_startedAt = {};
    m_doneAt = {};
    if (state() == ProviderState::Loading) {
        setStatusMessage(reason);
        setState(ProviderState::Error);
    }
}

void CodexProvider::forceAbort() {
    Provider::forceAbort();
    // recoverStalledProcess() already tears down the app-server process, clears
    // the phase machine and drops the provider to Error. Reuse it unconditionally
    // so a manual recover / watchdog abort matches the in-class recovery path.
    recoverStalledProcess(QStringLiteral("Codex CLI aborted (stuck after suspend)"));
}

void CodexProvider::stopProcess() {
    if (!m_proc || m_proc->state() == QProcess::NotRunning)
        return;

    m_proc->terminate();
    QPointer<QProcess> process = m_proc;
    QTimer::singleShot(1000, m_proc, [process]() {
        if (process && process->state() != QProcess::NotRunning)
            process->kill();
    });
}
