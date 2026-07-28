#include "antigravityprovider.h"
#include "util.h"

#include <QProcess>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QRegularExpression>
#include <QSslConfiguration>
#include <QSslSocket>
#include <QDebug>
#include <algorithm>

static const QString kUserStatusPath =
    QStringLiteral("/exa.language_server_pb.LanguageServerService/GetUserStatus");
static const QString kQuotaSummaryPath =
    QStringLiteral("/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary");

static bool looksLikeAgyLine(const QString &line) {
    const QString l = line.trimmed();
    if (l.isEmpty()) return false;
    // Bare CLI: "1234 agy" or ".../agy"
    if (l.contains(QRegularExpression(QStringLiteral(R"((^|[\s/])agy(\s|$))"))))
        return true;
    // Language server / app markers
    if (l.contains(QLatin1String("antigravity"), Qt::CaseInsensitive)
        && (l.contains(QLatin1String("language_server"))
            || l.contains(QLatin1String("language-server"))))
        return true;
    return false;
}

AntigravityProvider::AntigravityProvider(QObject *parent)
    : Provider(QStringLiteral("Antigravity"), parent)
{
    m_accent = QColor("#8B5CF6");

    // Cap any single probe at 15 s: if the peer accepts the TCP connection
    // but never answers (half-open socket), HttpProvider already enforces this,
    // but Antigravity talks to a localhost language server over raw QNetworkReply
    // and would otherwise hang until the 60 s suspend-watchdog kicks in.
    m_timeout.setSingleShot(true);
    m_timeout.setInterval(15000);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        qWarning() << "AntigravityProvider: request timed out";
        if (m_activeReply) {
            m_activeReply->disconnect(this); // cut the port-fallback chain
            m_activeReply->abort();
            m_activeReply->deleteLater();
            m_activeReply = nullptr;
        }
        fail(QStringLiteral("Antigravity probe timed out"));
    });

    recheckAvailability();
}

void AntigravityProvider::recheckAvailability() {
    // Async: never block the GUI thread with waitForFinished(). This runs at
    // plasmoid load (provider ctor), on popup open (recheckAll) and per-refresh,
    // so a synchronous 2 s wait would freeze the panel.
    if (m_availProbe)
        return;
    m_availProbe = new QProcess(this);
    connect(m_availProbe, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, [this](int, QProcess::ExitStatus) {
        QProcess *ps = m_availProbe;
        m_availProbe = nullptr;
        const QString out = QString::fromUtf8(ps->readAllStandardOutput());
        ps->deleteLater();
        bool found = false;
        const QStringList lines = out.split(QLatin1Char('\n'));
        for (const QString &line : lines) {
            if (looksLikeAgyLine(line)) {
                found = true;
                break;
            }
        }
        setAvailable(found);
        if (!found) {
            setState(ProviderState::Unavailable);
            setStatusMessage(QStringLiteral("Start Antigravity app or `agy` CLI"));
        } else if (state() == ProviderState::Unavailable) {
            setStatusMessage(QStringLiteral("`agy` detected — refresh to load quota"));
        }
    });
    m_availProbe->start(QStringLiteral("ps"),
                        {QStringLiteral("-ax"), QStringLiteral("-o"),
                         QStringLiteral("pid=,command=")});
}

void AntigravityProvider::refresh() {
    if (m_fetching) return;
    m_fetching = true;
    setState(ProviderState::Loading);
    m_timeout.start();
    detectProcess();
}

void AntigravityProvider::detectProcess() {
    QProcess *process = new QProcess(this);
    connect(process, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, [this, process](int, QProcess::ExitStatus status) {
        process->deleteLater();
        if (status != QProcess::NormalExit) {
            fail(QStringLiteral("ps failed"));
            return;
        }
        const QString output = QString::fromUtf8(process->readAllStandardOutput());
        ProcessInfo foundInfo;
        bool found = false;
        // Prefer language_server with CSRF; fall back to bare `agy`
        ProcessInfo agyOnly;
        for (const QString &line : output.split(QLatin1Char('\n'))) {
            if (!looksLikeAgyLine(line))
                continue;
            ProcessInfo info = parseProcessLine(line);
            if (info.pid <= 0) continue;
            found = true;
            if (!info.csrfToken.isEmpty()) {
                foundInfo = info;
                break;
            }
            if (agyOnly.pid == 0)
                agyOnly = info;
        }
        if (!found) {
            fail(QStringLiteral("Antigravity / agy not running"));
            setState(ProviderState::Unavailable);
            return;
        }
        if (foundInfo.pid == 0)
            foundInfo = agyOnly;
        setAvailable(true);
        findPorts(foundInfo);
    });
    process->start(QStringLiteral("ps"),
                   {QStringLiteral("-ax"), QStringLiteral("-o"), QStringLiteral("pid=,command=")});
}

AntigravityProvider::ProcessInfo AntigravityProvider::parseProcessLine(const QString &line) {
    ProcessInfo info;
    QString trimmed = line.trimmed();
    int spaceIdx = trimmed.indexOf(QLatin1Char(' '));
    if (spaceIdx < 0) {
        // just pid?
        info.pid = trimmed.toInt();
        return info;
    }
    info.pid = trimmed.left(spaceIdx).toInt();
    info.commandLine = trimmed.mid(spaceIdx + 1);

    static QRegularExpression csrfRx(QStringLiteral(R"(--csrf_token[=\s]+([^\s]+))"));
    auto m = csrfRx.match(info.commandLine);
    if (m.hasMatch())
        info.csrfToken = m.captured(1);

    static QRegularExpression portRx(QStringLiteral(R"(--extension_server_port[=\s]+(\d+))"));
    auto pm = portRx.match(info.commandLine);
    if (pm.hasMatch())
        info.extensionPort = pm.captured(1).toInt();

    return info;
}

void AntigravityProvider::findPorts(const ProcessInfo &info) {
    QString lsof = findExecutableExtra(QStringLiteral("lsof"));
    if (lsof.isEmpty()) {
        if (info.extensionPort > 0 && !info.csrfToken.isEmpty()) {
            probePorts({info.extensionPort}, info);
            return;
        }
        fail(QStringLiteral("lsof not found — install it to probe agy ports securely"));
        return;
    }

    QProcess *lp = new QProcess(this);
    connect(lp, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, [this, lp, info](int, QProcess::ExitStatus) {
        lp->deleteLater();
        QList<int> ports = parseLsofOutput(QString::fromUtf8(lp->readAllStandardOutput()));
        if (ports.isEmpty() && info.extensionPort > 0)
            ports << info.extensionPort;
        if (ports.isEmpty()) {
            fail(QStringLiteral("No listening ports for agy"));
            return;
        }
        probePorts(ports, info);
    });
    lp->start(lsof, {QStringLiteral("-nP"), QStringLiteral("-iTCP"),
                     QStringLiteral("-sTCP:LISTEN"), QStringLiteral("-a"),
                     QStringLiteral("-p"), QString::number(info.pid)});
}

QList<int> AntigravityProvider::parseLsofOutput(const QString &output) {
    QList<int> ports;
    static QRegularExpression portRx(QStringLiteral(R"(:(\d+)\s+\(LISTEN\))"));
    for (const QString &line : output.split(QLatin1Char('\n'))) {
        auto m = portRx.match(line);
        if (m.hasMatch()) {
            int p = m.captured(1).toInt();
            if (p > 0 && !ports.contains(p))
                ports.append(p);
        }
    }
    std::sort(ports.begin(), ports.end());
    return ports;
}

void AntigravityProvider::probePorts(const QList<int> &ports, const ProcessInfo &info) {
    // Try all ports until one returns quota (agy often has 2 listeners)
    tryPorts(ports, 0, info.csrfToken);
}

void AntigravityProvider::tryPorts(const QList<int> &ports, int index, const QString &token) {
    if (index >= ports.size()) {
        fail(QStringLiteral("No Antigravity port answered with quota"));
        return;
    }
    fetchQuota(ports.at(index), token, ports, index);
}

void AntigravityProvider::fetchQuota(int port, const QString &token,
                                    const QList<int> &ports, int index) {
    QUrl url;
    url.setScheme(QStringLiteral("https"));
    url.setHost(QStringLiteral("127.0.0.1"));
    url.setPort(port);
    url.setPath(kQuotaSummaryPath);

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    if (!token.isEmpty())
        req.setRawHeader("X-Codeium-Csrf-Token", token.toUtf8());
    req.setRawHeader("Connect-Protocol-Version", "1");
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                       QNetworkRequest::ManualRedirectPolicy);

    QSslConfiguration ssl = QSslConfiguration::defaultConfiguration();
    ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
    req.setSslConfiguration(ssl);

    QJsonObject meta{{QStringLiteral("ideName"), QStringLiteral("antigravity")},
                     {QStringLiteral("extensionName"), QStringLiteral("antigravity")},
                     {QStringLiteral("ideVersion"), QStringLiteral("unknown")},
                     {QStringLiteral("locale"), QStringLiteral("en")}};
    QByteArray body = QJsonDocument(QJsonObject{{QStringLiteral("metadata"), meta}}).toJson();

    QNetworkReply *reply = m_nam.post(req, body);
    m_activeReply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, port, token, ports, index, meta]() {
        reply->deleteLater();
        if (m_activeReply == reply)
            m_activeReply = nullptr;
        if (reply->error() != QNetworkReply::NoError) {
            // try GetUserStatus on same port, then next port
            fetchUserStatusFallback(port, token, ports, index, meta);
            return;
        }
        if (applyQuotaSummary(QJsonDocument::fromJson(reply->readAll()).object())) {
            m_timeout.stop();
            m_fetching = false;
            return;
        }
        fetchUserStatusFallback(port, token, ports, index, meta);
    });
}

void AntigravityProvider::fetchUserStatusFallback(int port, const QString &token,
                                                  const QList<int> &ports, int index,
                                                  const QJsonObject &meta) {
    QUrl url;
    url.setScheme(QStringLiteral("https"));
    url.setHost(QStringLiteral("127.0.0.1"));
    url.setPort(port);
    url.setPath(kUserStatusPath);

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    if (!token.isEmpty())
        req.setRawHeader("X-Codeium-Csrf-Token", token.toUtf8());
    req.setRawHeader("Connect-Protocol-Version", "1");
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                       QNetworkRequest::ManualRedirectPolicy);
    QSslConfiguration ssl = QSslConfiguration::defaultConfiguration();
    ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
    req.setSslConfiguration(ssl);

    QNetworkReply *r2 = m_nam.post(req, QJsonDocument(QJsonObject{{QStringLiteral("metadata"), meta}}).toJson());
    m_activeReply = r2;
    connect(r2, &QNetworkReply::finished, this, [this, r2, ports, index, token]() {
        r2->deleteLater();
        if (m_activeReply == r2)
            m_activeReply = nullptr;
        if (r2->error() == QNetworkReply::NoError
            && applyUserStatus(QJsonDocument::fromJson(r2->readAll()).object())) {
            m_timeout.stop();
            m_fetching = false;
            return;
        }
        // next port
        tryPorts(ports, index + 1, token);
    });
}

bool AntigravityProvider::applyQuotaSummary(const QJsonObject &root) {
    QJsonObject response = root.value(QStringLiteral("response")).toObject();
    if (response.isEmpty())
        response = root;
    QJsonArray groups = response.value(QStringLiteral("groups")).toArray();
    if (groups.isEmpty())
        return false;

    UsageSnapshot snap;
    snap.timestamp = QDateTime::currentDateTime();
    for (const QJsonValue &gv : groups) {
        QJsonObject g = gv.toObject();
        QString gName = g.value(QStringLiteral("displayName")).toString();
        // Shorten group names for UI
        if (gName.contains(QLatin1String("Gemini"), Qt::CaseInsensitive))
            gName = QStringLiteral("Gemini");
        else if (gName.contains(QLatin1String("Claude"), Qt::CaseInsensitive)
                 || gName.contains(QLatin1String("GPT"), Qt::CaseInsensitive))
            gName = QStringLiteral("Claude+GPT");

        for (const QJsonValue &bv : g.value(QStringLiteral("buckets")).toArray()) {
            QJsonObject b = bv.toObject();
            UsageLimit lim;
            QString bucket = b.value(QStringLiteral("displayName")).toString(
                b.value(QStringLiteral("bucketId")).toString());
            lim.label = gName + QStringLiteral(" · ") + bucket;
            lim.total = 100.0;
            lim.unit = QStringLiteral("%");
            double rem = b.value(QStringLiteral("remainingFraction")).toDouble(-1);
            if (rem < 0)
                rem = b.value(QStringLiteral("remaining")).toObject()
                          .value(QStringLiteral("remainingFraction")).toDouble(0);
            lim.used = (1.0 - rem) * 100.0;
            lim.resetDescription = formatResetFromIso(b.value(QStringLiteral("resetTime")).toString());
            if (lim.resetDescription.isEmpty())
                lim.resetDescription = b.value(QStringLiteral("description")).toString();
            snap.limits.append(lim);
        }
    }
    if (snap.limits.isEmpty())
        return false;
    setSnapshot(snap);
    return true;
}

bool AntigravityProvider::applyUserStatus(const QJsonObject &root) {
    QJsonObject userStatus = root.value(QStringLiteral("userStatus")).toObject();
    QJsonArray configs = userStatus.value(QStringLiteral("cascadeModelConfigData")).toObject()
                             .value(QStringLiteral("clientModelConfigs")).toArray();
    if (configs.isEmpty())
        return false;

    UsageSnapshot snap;
    snap.timestamp = QDateTime::currentDateTime();
    for (const QJsonValue &v : configs) {
        QJsonObject c = v.toObject();
        QJsonObject q = c.value(QStringLiteral("quotaInfo")).toObject();
        if (!q.contains(QStringLiteral("remainingFraction"))) continue;
        UsageLimit lim;
        lim.label = c.value(QStringLiteral("label")).toString(QStringLiteral("Model"));
        lim.total = 100.0;
        lim.unit = QStringLiteral("%");
        lim.used = (1.0 - q.value(QStringLiteral("remainingFraction")).toDouble()) * 100.0;
        lim.resetDescription = formatResetFromIso(q.value(QStringLiteral("resetTime")).toString());
        snap.limits.append(lim);
    }
    if (snap.limits.isEmpty())
        return false;

    QList<UsageLimit> curated;
    auto pick = [&](const QString &needle, const QString &label) {
        for (const auto &l : snap.limits) {
            if (l.label.contains(needle, Qt::CaseInsensitive)) {
                UsageLimit c = l;
                c.label = label;
                curated.append(c);
                return;
            }
        }
    };
    pick(QStringLiteral("claude"), QStringLiteral("Claude"));
    pick(QStringLiteral("pro"), QStringLiteral("Pro"));
    pick(QStringLiteral("flash"), QStringLiteral("Flash"));
    if (!curated.isEmpty())
        snap.limits = curated;
    setSnapshot(snap);
    return true;
}

void AntigravityProvider::fail(const QString &msg) {
    m_timeout.stop();
    qWarning() << "AntigravityProvider:" << msg;
    setStatusMessage(msg);
    if (state() != ProviderState::Unavailable)
        setState(ProviderState::Error);
    m_fetching = false;
}

void AntigravityProvider::forceAbort() {
    Provider::forceAbort();
    m_timeout.stop();
    if (m_activeReply) {
        m_activeReply->abort();
        m_activeReply->deleteLater();
        m_activeReply = nullptr;
    }
    m_fetching = false;
    setStatusMessage(QStringLiteral("Antigravity probe aborted (stuck after suspend)"));
    setState(ProviderState::Error);
}
