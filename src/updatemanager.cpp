#include "updatemanager.h"

#include "logging.h"
#include "platform/platform.h"

#include <QDateTime>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QVersionNumber>

namespace {
constexpr qint64 kCheckIntervalMs = 24 * 60 * 60 * 1000;
constexpr int kPollMs = 60 * 60 * 1000;
} // namespace

UpdateManager::UpdateManager(QObject *parent) : QObject(parent) {
    // Short timer plus wall clock: a single 24 h timer stops during sleep.
    m_timer.setInterval(kPollMs);
    m_timer.setTimerType(Qt::VeryCoarseTimer);
    connect(&m_timer, &QTimer::timeout, this, &UpdateManager::checkIfDue);
}

QString UpdateManager::currentVersion() const {
    return QStringLiteral(AIUSAGE_VERSION_STRING);
}

QString UpdateManager::releasesUrl() const {
    // The variable is for tests; the installers honour it as well.
    return qEnvironmentVariable("AIUSAGE_RELEASES_URL",
        QStringLiteral("https://github.com/Mfarro1522/kde-ai-usage-visualizer/releases"));
}

bool UpdateManager::isAvailable() const {
    return QVersionNumber::fromString(m_latest) > QVersionNumber::fromString(currentVersion());
}

bool UpdateManager::canInstall() const {
    return Platform::canRunUpdater();
}

void UpdateManager::setState(State state) {
    m_state = state;
    emit changed();
}

void UpdateManager::start() {
    if (m_timer.isActive())
        return;
    m_timer.start();
    checkIfDue();
}

void UpdateManager::checkIfDue() {
    const qint64 age = QDateTime::currentMSecsSinceEpoch() - m_lastCheckMs;
    if (age < 0 || age >= kCheckIntervalMs)
        check();
}

void UpdateManager::check() {
    if (m_state == Checking || m_state == Installing)
        return;
    m_lastCheckMs = QDateTime::currentMSecsSinceEpoch();
    setState(Checking);

    // /releases/latest redirects to /releases/tag/vX.Y.Z. Unlike the REST API it
    // has no hourly limit per IP address, and it needs no JSON.
    QNetworkRequest request(QUrl(releasesUrl() + QStringLiteral("/latest")));
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::ManualRedirectPolicy);
    request.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("kde-ai-usage-visualizer"));
    request.setTransferTimeout(15000);
    QNetworkReply *reply = m_network.head(request);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        const QString target = reply->header(QNetworkRequest::LocationHeader).toUrl().path();
        static const QRegularExpression tag(QStringLiteral(R"(/tag/v(\d+\.\d+\.\d+)$)"));
        const auto match = tag.match(target);
        if (reply->error() != QNetworkReply::NoError || !match.hasMatch()) {
            qCWarning(aiUsage) << "UpdateManager: check failed:" << reply->error() << target;
            setState(CheckFailed);
            return;
        }
        m_latest = match.captured(1);
        setState(isAvailable() ? Idle : UpToDate);
    });
}

void UpdateManager::install() {
    if (m_state == Checking || m_state == Installing || !isAvailable() || !canInstall())
        return;
    setState(Installing);
    Platform::runUpdater(this, [this](bool ok) {
        // Normally not reached on success: the installer restarted us.
        if (!ok)
            qCWarning(aiUsage) << "UpdateManager: the installer failed";
        setState(ok ? Idle : InstallFailed);
    });
}
