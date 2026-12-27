#include "antigravityprovider.h"
#include "util.h"
#include "quoparsers.h"

#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QRegularExpression>
#include <QSslConfiguration>
#include <QSslSocket>
#include <QDebug>
#include "platform/platform.h"

static const QString kUserStatusPath =
    QStringLiteral("/exa.language_server_pb.LanguageServerService/GetUserStatus");
static const QString kQuotaSummaryPath =
    QStringLiteral("/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary");

static bool looksLikeAgyLine(const QString &line) {
    const QString l = line.trimmed();
    if (l.isEmpty()) return false;
    // Bare CLI: "1234 agy", ".../agy" or, on Windows, "...\agy.exe" (maybe quoted)
    if (l.contains(QRegularExpression(QStringLiteral(R"re((^|[\s/\\"])agy(\.exe)?("|\s|$))re"))))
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
        fail(tr("Antigravity probe timed out"));
    });

    recheckAvailability();
}

void AntigravityProvider::recheckAvailability() {
    // Async: never block the GUI thread with waitForFinished(). This runs at
    // plasmoid load (provider ctor), on popup open (recheckAll) and per-refresh,
    // so a synchronous 2 s wait would freeze the panel.
    if (m_availProbing)
        return;
    m_availProbing = true;
    Platform::listProcesses(this, [this](bool, const QStringList &lines) {
        m_availProbing = false;
        bool found = false;
        for (const QString &line : lines) {
            if (looksLikeAgyLine(line)) {
                found = true;
                break;
            }
        }
        setAvailable(found);
        if (!found) {
            setState(ProviderState::Unavailable);
            setStatusMessage(tr("Start Antigravity app or `agy` CLI"));
        } else if (state() == ProviderState::Unavailable) {
            setStatusMessage(tr("`agy` detected — refresh to load quota"));
        }
    });
}

void AntigravityProvider::refresh() {
    if (m_fetching) return;
    m_fetching = true;
    setState(ProviderState::Loading);
    m_timeout.start();
    detectProcess();
}

void AntigravityProvider::detectProcess() {
    Platform::listProcesses(this, [this](bool ok, const QStringList &lines) {
        if (!ok) {
            fail(tr("ps failed"));
            return;
        }
        ProcessInfo foundInfo;
        bool found = false;
        // Prefer language_server with CSRF; fall back to bare `agy`
        ProcessInfo agyOnly;
        for (const QString &line : lines) {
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
            fail(tr("Antigravity / agy not running"));
            setState(ProviderState::Unavailable);
            return;
        }
        if (foundInfo.pid == 0)
            foundInfo = agyOnly;
        setAvailable(true);
        findPorts(foundInfo);
    });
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
    Platform::listListeningPorts(this, info.pid,
                                 [this, info](bool supported, const QList<int> &listening) {
        if (!supported) {
            if (info.extensionPort > 0 && !info.csrfToken.isEmpty()) {
                probePorts({info.extensionPort}, info);
                return;
            }
            fail(tr("lsof not found — install it to probe agy ports securely"));
            return;
        }
        QList<int> ports = listening;
        if (ports.isEmpty() && info.extensionPort > 0)
            ports << info.extensionPort;
        if (ports.isEmpty()) {
            fail(tr("No listening ports for agy"));
            return;
        }
        probePorts(ports, info);
    });
}

void AntigravityProvider::probePorts(const QList<int> &ports, const ProcessInfo &info) {
    // Try all ports until one returns quota (agy often has 2 listeners)
    tryPorts(ports, 0, info.csrfToken);
}

void AntigravityProvider::tryPorts(const QList<int> &ports, int index, const QString &token) {
    if (index >= ports.size()) {
        fail(tr("No Antigravity port answered with quota"));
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
    const UsageSnapshot snap = QuoParsers::parseAgyQuotaSummary(root);
    if (snap.limits.isEmpty())
        return false;
    setSnapshot(snap);
    return true;
}

bool AntigravityProvider::applyUserStatus(const QJsonObject &root) {
    const UsageSnapshot snap = QuoParsers::parseAgyUserStatus(root);
    if (snap.limits.isEmpty())
        return false;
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
    setStatusMessage(tr("Antigravity probe aborted (stuck after suspend)"));
    setState(ProviderState::Error);
}
