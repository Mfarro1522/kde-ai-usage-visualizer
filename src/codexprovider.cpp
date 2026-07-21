#include "codexprovider.h"
#include "util.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QJsonArray>
#include <QDebug>
#include <QDir>

CodexProvider::CodexProvider(QObject *parent)
    : Provider(QStringLiteral("Codex"), parent)
{
    m_accent = QColor("#10A37F");
    recheckAvailability();
}

CodexProvider::~CodexProvider() {
    if (m_proc) {
        m_proc->kill();
        m_proc->deleteLater();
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
    if (m_phase != Phase::Idle && m_phase != Phase::Done)
        return;

    recheckAvailability();
    if (!isAvailable()) {
        setState(ProviderState::Unavailable);
        return;
    }

    if (m_proc) {
        m_proc->kill();
        m_proc->deleteLater();
        m_proc = nullptr;
    }

    m_buf.clear();
    m_phase = Phase::Init;
    setState(ProviderState::Loading);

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
    QJsonObject clientInfo{{QStringLiteral("name"), QStringLiteral("planfuel")},
                           {QStringLiteral("version"), QStringLiteral("0.3.0")}};
    QJsonObject params{{QStringLiteral("clientInfo"), clientInfo}};
    m_initId = m_nextId++;
    sendJson({{QStringLiteral("id"), m_initId},
              {QStringLiteral("method"), QStringLiteral("initialize")},
              {QStringLiteral("params"), params}});
}

void CodexProvider::onReadyRead() {
    if (!m_proc) return;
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
        sendJson({{QStringLiteral("method"), QStringLiteral("initialized")}});
        m_limitsId = m_nextId++;
        m_phase = Phase::Fetching;
        sendJson({{QStringLiteral("id"), m_limitsId},
                  {QStringLiteral("method"), QStringLiteral("account/rateLimits/read")}});
        return;
    }

    if (id == m_limitsId) {
        QJsonObject root = msg.value(QStringLiteral("result")).toObject();
        QJsonObject rate = root.value(QStringLiteral("rateLimits")).toObject();
        if (rate.isEmpty())
            rate = root; // some versions nest differently

        auto parseWin = [](const QString &label, const QJsonObject &win) {
            UsageLimit lim;
            lim.label = label;
            lim.total = 100.0;
            lim.unit = QStringLiteral("%");
            if (win.isEmpty()) return lim;
            lim.used = win.value(QStringLiteral("usedPercent")).toDouble(
                win.value(QStringLiteral("used_percent")).toDouble());
            lim.resetDescription = win.value(QStringLiteral("resetDescription")).toString(
                win.value(QStringLiteral("reset_description")).toString());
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

        snap.limits.append(parseWin(QStringLiteral("Session"), primary));
        snap.limits.append(parseWin(QStringLiteral("Weekly"), secondary));

        // Drop empty windows
        QList<UsageLimit> cleaned;
        for (const auto &l : snap.limits) {
            if (l.total > 0 && (l.used > 0 || !l.resetDescription.isEmpty() || !primary.isEmpty()))
                cleaned.append(l);
        }
        if (cleaned.isEmpty() && (!primary.isEmpty() || !secondary.isEmpty()))
            cleaned = snap.limits;
        snap.limits = cleaned;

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
    m_phase = Phase::Done;
    if (m_proc) {
        m_proc->terminate();
    }
}

void CodexProvider::fail(const QString &msg) {
    qWarning() << "CodexProvider:" << msg;
    setStatusMessage(msg);
    setState(ProviderState::Error);
    m_phase = Phase::Done;
    if (m_proc)
        m_proc->terminate();
}

void CodexProvider::onFinished(int, QProcess::ExitStatus) {
    if (m_phase != Phase::Done && m_phase != Phase::Idle) {
        // Unexpected exit before we got data
        if (state() == ProviderState::Loading) {
            setStatusMessage(QStringLiteral("Codex CLI exited early — try `codex login`"));
            setState(ProviderState::Error);
        }
    }
    m_phase = Phase::Idle;
}

void CodexProvider::onError(QProcess::ProcessError err) {
    if (m_phase == Phase::Done) return;
    Q_UNUSED(err);
    fail(QStringLiteral("Failed to start codex CLI"));
    m_phase = Phase::Idle;
}
