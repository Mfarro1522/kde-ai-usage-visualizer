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

AntigravityProvider::AntigravityProvider(QObject *parent)
    : Provider(QStringLiteral("Antigravity"), parent)
{
    m_accent = QColor("#8B5CF6");
    recheckAvailability();
}

void AntigravityProvider::recheckAvailability() {
    // Best-effort: look for language_server process with antigravity marker
    QProcess ps;
    ps.start(QStringLiteral("ps"), {QStringLiteral("-ax"), QStringLiteral("-o"), QStringLiteral("pid=,command=")});
    ps.waitForFinished(2000);
    const QString out = QString::fromUtf8(ps.readAllStandardOutput());
    const bool found = out.contains(QLatin1String("antigravity"), Qt::CaseInsensitive)
                    && (out.contains(QLatin1String("language_server"))
                        || out.contains(QLatin1String("language-server"))
                        || out.contains(QLatin1String("agy")));
    setAvailable(found);
    if (!found) {
        setState(ProviderState::Unavailable);
        setStatusMessage(QStringLiteral("Start Antigravity app or `agy` CLI"));
    } else {
        setStatusMessage(QStringLiteral("Language server detected"));
    }
}

void AntigravityProvider::refresh() {
    if (m_fetching) return;
    m_fetching = true;
    setState(ProviderState::Loading);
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
        for (const QString &line : output.split(QLatin1Char('\n'))) {
            if (!line.contains(QLatin1String("antigravity"), Qt::CaseInsensitive))
                continue;
            if (!line.contains(QLatin1String("language_server"))
                && !line.contains(QLatin1String("language-server"))
                && !line.contains(QLatin1String("agy")))
                continue;
            foundInfo = parseProcessLine(line);
            if (foundInfo.pid > 0) {
                found = true;
                if (!foundInfo.csrfToken.isEmpty())
                    break;
            }
        }
        if (found) {
            setAvailable(true);
            findPorts(foundInfo);
        } else {
            fail(QStringLiteral("Antigravity language server not running"));
            setState(ProviderState::Unavailable);
        }
    });
    process->start(QStringLiteral("ps"),
                   {QStringLiteral("-ax"), QStringLiteral("-o"), QStringLiteral("pid=,command=")});
}

AntigravityProvider::ProcessInfo AntigravityProvider::parseProcessLine(const QString &line) {
    ProcessInfo info;
    QString trimmed = line.trimmed();
    int spaceIdx = trimmed.indexOf(QLatin1Char(' '));
    if (spaceIdx < 0) return info;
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
        if (info.extensionPort > 0) {
            probePorts({info.extensionPort}, info);
            return;
        }
        fail(QStringLiteral("lsof not found and no extension port"));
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
            fail(QStringLiteral("No listening ports for Antigravity"));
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
    // Prefer last (often the HTTPS connect port)
    int target = ports.isEmpty() ? 0 : ports.last();
    if (target <= 0) {
        fail(QStringLiteral("No port to probe"));
        return;
    }
    fetchUserStatus(target, info.csrfToken);
}

void AntigravityProvider::fetchUserStatus(int port, const QString &token) {
    // Prefer quota summary, fall back handled in reply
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

    QSslConfiguration ssl = QSslConfiguration::defaultConfiguration();
    ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
    req.setSslConfiguration(ssl);

    QJsonObject meta{{QStringLiteral("ideName"), QStringLiteral("antigravity")},
                     {QStringLiteral("extensionName"), QStringLiteral("antigravity")},
                     {QStringLiteral("ideVersion"), QStringLiteral("unknown")},
                     {QStringLiteral("locale"), QStringLiteral("en")}};
    QJsonObject body{{QStringLiteral("metadata"), meta}};

    QNetworkReply *reply = m_nam.post(req, QJsonDocument(body).toJson());
    connect(reply, &QNetworkReply::finished, this, [this, reply, port, token]() {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            // Fallback GetUserStatus
            QUrl url2;
            url2.setScheme(QStringLiteral("https"));
            url2.setHost(QStringLiteral("127.0.0.1"));
            url2.setPort(port);
            url2.setPath(kUserStatusPath);
            QNetworkRequest req2(url2);
            req2.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
            if (!token.isEmpty())
                req2.setRawHeader("X-Codeium-Csrf-Token", token.toUtf8());
            req2.setRawHeader("Connect-Protocol-Version", "1");
            QSslConfiguration ssl = QSslConfiguration::defaultConfiguration();
            ssl.setPeerVerifyMode(QSslSocket::VerifyNone);
            req2.setSslConfiguration(ssl);
            QJsonObject meta{{QStringLiteral("ideName"), QStringLiteral("antigravity")},
                             {QStringLiteral("extensionName"), QStringLiteral("antigravity")},
                             {QStringLiteral("ideVersion"), QStringLiteral("unknown")},
                             {QStringLiteral("locale"), QStringLiteral("en")}};
            QNetworkReply *r2 = m_nam.post(req2, QJsonDocument(QJsonObject{{QStringLiteral("metadata"), meta}}).toJson());
            connect(r2, &QNetworkReply::finished, this, [this, r2]() {
                r2->deleteLater();
                m_fetching = false;
                if (r2->error() != QNetworkReply::NoError) {
                    fail(QStringLiteral("Local API error: ") + r2->errorString());
                    return;
                }
                QJsonObject root = QJsonDocument::fromJson(r2->readAll()).object();
                QJsonObject userStatus = root.value(QStringLiteral("userStatus")).toObject();
                QJsonArray configs = userStatus.value(QStringLiteral("cascadeModelConfigData")).toObject()
                                         .value(QStringLiteral("clientModelConfigs")).toArray();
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
                // Prefer a short curated set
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
                if (snap.limits.isEmpty()) {
                    fail(QStringLiteral("No quota in Antigravity response"));
                    return;
                }
                setSnapshot(snap);
            });
            return;
        }

        m_fetching = false;
        QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
        // RetrieveUserQuotaSummary shape: response.groups[].buckets[]
        QJsonObject response = root.value(QStringLiteral("response")).toObject();
        if (response.isEmpty())
            response = root;
        QJsonArray groups = response.value(QStringLiteral("groups")).toArray();
        UsageSnapshot snap;
        snap.timestamp = QDateTime::currentDateTime();
        for (const QJsonValue &gv : groups) {
            QJsonObject g = gv.toObject();
            QString gName = g.value(QStringLiteral("displayName")).toString();
            for (const QJsonValue &bv : g.value(QStringLiteral("buckets")).toArray()) {
                QJsonObject b = bv.toObject();
                UsageLimit lim;
                lim.label = b.value(QStringLiteral("displayName")).toString(
                    gName + QStringLiteral(" ") + b.value(QStringLiteral("bucketId")).toString());
                lim.total = 100.0;
                lim.unit = QStringLiteral("%");
                double rem = b.value(QStringLiteral("remaining")).toObject()
                                 .value(QStringLiteral("remainingFraction")).toDouble(-1);
                if (rem < 0)
                    rem = b.value(QStringLiteral("remainingFraction")).toDouble(0);
                lim.used = (1.0 - rem) * 100.0;
                lim.resetDescription = b.value(QStringLiteral("description")).toString();
                snap.limits.append(lim);
            }
        }
        if (snap.limits.isEmpty()) {
            fail(QStringLiteral("Empty quota summary"));
            return;
        }
        setSnapshot(snap);
    });
}

void AntigravityProvider::fail(const QString &msg) {
    qWarning() << "AntigravityProvider:" << msg;
    setStatusMessage(msg);
    if (state() != ProviderState::Unavailable)
        setState(ProviderState::Error);
    m_fetching = false;
}
