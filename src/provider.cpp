#include "provider.h"
#include "logging.h"
#include "util.h"

#include <QFile>
#include <QDir>
#include <QStandardPaths>
#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>

#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>

#include "securesettings.h"

Provider::Provider(const QString &name, QObject *parent)
    : QObject(parent), m_name(name)
{
    // Default enable: true unless user disabled (provider_enabled_<slug>)
    const QString slug = slugForProvider(name);
    const QString key = QStringLiteral("provider_enabled_%1").arg(slug);
    if (SecureSettings::contains(key))
        m_enabled = SecureSettings::valueBool(key, true);

    // Pre-populate from on-disk cache so the panel shows the last known
    // reading immediately on startup, instead of "—" until the first
    // successful network round-trip lands. Loaded as Active so the UI
    // does not flicker into the Unavailable state for one tick.
    loadCachedSnapshot();

    // Seed the wall-clock so the resume watchdog does not treat the very
    // first cycle as stale (it starts in Loading at m_state initialisation).
    m_refreshStartedAtMs = QDateTime::currentMSecsSinceEpoch();
}

QString Provider::displayName() const {
    return m_name;
}

QString Provider::brandIconPath() const {
    return brandIconDarkPath();
}

QString Provider::brandIconLightPath() const {
    return brandIconPathForTheme(QStringLiteral("light"));
}

QString Provider::brandIconDarkPath() const {
    return brandIconPathForTheme(QStringLiteral("dark"));
}

QString Provider::brandIconPathForTheme(const QString &theme) const {
    // Icon paths are resolved by probing the FS (~96 stat calls worst case);
    // QML queries this per repaint. Cache hits only — a package installed
    // after startup still appears on first successful resolve.
    const QString cacheKey = m_name + QLatin1Char('|') + theme;
    const auto it = m_iconCache.constFind(cacheKey);
    if (it != m_iconCache.constEnd())
        return it.value();

    // Icon filenames drop spaces entirely (no underscore): "Claude Code" →
    // "claudecode", NOT "claude_code". This deliberately differs from
    // slugForProvider() which is used for settings keys / cache paths.
    QString slug = m_name.toLower();
    slug.replace(QLatin1Char('.'), QLatin1String());
    slug.replace(QLatin1Char(' '), QLatin1String());

    // Aliases for asset filenames that differ from display name
    QStringList slugs{slug};
    if (slug == QLatin1String("claude"))
        slugs << QStringLiteral("claudecode") << QStringLiteral("anthropic");
    if (slug == QLatin1String("codex"))
        slugs << QStringLiteral("openai");
    if (slug == QLatin1String("opencode"))
        slugs << QStringLiteral("opencode-go");

    QStringList candidates;
    for (const QString &s : slugs) {
        candidates << QStringLiteral("%1-%2.svg").arg(s, theme)
                   << QStringLiteral("%1-%2.png").arg(s, theme)
                   << QStringLiteral("%1-color-%2.svg").arg(s, theme)
                   << QStringLiteral("%1-color-%2.png").arg(s, theme);
        // Generic assets are a safe final fallback for the historical/dark
        // property. A missing light variant should stay missing so QML can
        // deliberately fall back to the known dark path.
        if (theme == QLatin1String("dark")) {
            candidates << QStringLiteral("%1-color.svg").arg(s)
                       << QStringLiteral("%1-color.png").arg(s)
                       << QStringLiteral("%1.svg").arg(s)
                       << QStringLiteral("%1.png").arg(s);
        }
    }

    QStringList roots;
    QDir binDir(QCoreApplication::applicationDirPath());
    roots << binDir.absoluteFilePath("../resources");
    roots << binDir.absoluteFilePath("../share/plasma/plasmoids/io.github.mfarro1522.aiusage/resources");
    roots << binDir.absoluteFilePath("resources");
    QString dataHome = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    roots << dataHome + "/plasma/plasmoids/io.github.mfarro1522.aiusage/resources";
    roots << QStringLiteral("/usr/share/plasma/plasmoids/io.github.mfarro1522.aiusage/resources");
    roots << QStringLiteral("/usr/local/share/plasma/plasmoids/io.github.mfarro1522.aiusage/resources");
    const QStringList dataRoots = QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation);
    for (const QString &dr : dataRoots)
        roots << dr + "/plasma/plasmoids/io.github.mfarro1522.aiusage/resources";

    for (const QString &root : roots) {
        QDir d(root);
        if (!d.exists()) continue;
        for (const QString &c : candidates) {
            QString p = d.absoluteFilePath(c);
            if (QFile::exists(p)) {
                m_iconCache.insert(cacheKey, p);
                return p;
            }
        }
    }
    return {};
}

QColor Provider::accentColor() const {
    return m_accent;
}

QList<UsageLimit> Provider::limits() const {
    return m_snapshot.limits;
}

void Provider::setEnabled(bool on) {
    if (m_enabled == on) {
        // Still persist so other processes see it
        const QString slug = slugForProvider(m_name);
        SecureSettings::setValue(QStringLiteral("provider_enabled_%1").arg(slug), on);
        return;
    }
    m_enabled = on;
    const QString slug = slugForProvider(m_name);
    SecureSettings::setValue(QStringLiteral("provider_enabled_%1").arg(slug), on);
    emit enabledChanged();
    emit changed();
}

void Provider::reloadEnabledFromSettings() {
    const QString slug = slugForProvider(m_name);
    const QString key = QStringLiteral("provider_enabled_%1").arg(slug);
    // Force re-read from disk (Settings dialog writes in another process)
    SecureSettings::sync();
    if (!SecureSettings::contains(key))
        return;
    const bool on = SecureSettings::valueBool(key, true);
    if (m_enabled == on)
        return;
    m_enabled = on;
    emit enabledChanged();
    emit changed();
}

void Provider::setSnapshot(const UsageSnapshot &snap) {
    m_snapshot = snap;
    setState(ProviderState::Active);
    setAvailable(true);
    setStatusMessage({});
    saveCachedSnapshot();
    emit dataChanged();
    emit changed();
}

void Provider::setState(ProviderState s) {
    if (m_state == s) return;
    m_state = s;
    // Stamp the wall-clock on every (re)entry into Loading so the registry's
    // resume watchdog can measure how long this cycle has been running, even
    // across suspend. Cleared by forceAbort() on the way out of a stall.
    if (s == ProviderState::Loading)
        m_refreshStartedAtMs = QDateTime::currentMSecsSinceEpoch();
    emit stateChanged();
    emit changed();
}

void Provider::forceAbort() {
    // Base behaviour: clear the Loading-start stamp so a subsequent setState
    // (Error, set by subclasses) does not race with the watchdog. Subclasses
    // MUST override and call this first, then release their own resources.
    m_refreshStartedAtMs = 0;
}

void Provider::setAvailable(bool ok) {
    if (m_available == ok) return;
    m_available = ok;
    emit availabilityChanged();
    emit changed();
}

void Provider::setStatusMessage(const QString &msg) {
    if (m_statusMessage == msg) return;
    m_statusMessage = msg;
    emit statusMessageChanged();
    emit changed();
}

// ── On-disk cache of the last successful reading ───────────────────────────
//
// Purpose: show the last known quota value on startup / after a transient
// network failure, instead of "—" until the next successful fetch lands.
// Stored under GenericDataLocation (XDG_DATA_HOME) as JSON, one file per
// provider. The cache is best-effort — any read/parse failure is silently
// ignored and the provider simply starts empty.

QString Provider::cachePath() const {
    const QString slug = slugForProvider(m_name);
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                        + QStringLiteral("/aiusage/cache");
    QDir().mkpath(dir);
    return dir + QLatin1Char('/') + slug + QStringLiteral(".json");
}

void Provider::loadCachedSnapshot() {
    QFile f(cachePath());
    if (!f.open(QIODevice::ReadOnly)) return;

    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject()) return;
    const QJsonObject root = doc.object();

    // Reject cache older than 7 days — better to show nothing than a stale
    // number that misleads the user.
    const QDateTime cachedAt = QDateTime::fromString(
        root.value(QStringLiteral("timestamp")).toString(), Qt::ISODate);
    if (!cachedAt.isValid()) return;
    const qint64 ageDays = cachedAt.daysTo(QDateTime::currentDateTime());
    if (ageDays > 7) {
        qCDebug(aiUsage) << "Provider" << m_name << ": cache stale (" << ageDays << "days), ignoring";
        return;
    }

    UsageSnapshot snap;
    snap.timestamp = cachedAt;
    const QJsonArray limits = root.value(QStringLiteral("limits")).toArray();
    for (const QJsonValue &v : limits) {
        const QJsonObject o = v.toObject();
        UsageLimit lim;
        lim.label = o.value(QStringLiteral("label")).toString();
        lim.used = o.value(QStringLiteral("used")).toDouble();
        lim.total = o.value(QStringLiteral("total")).toDouble();
        lim.unit = o.value(QStringLiteral("unit")).toString();
        lim.resetDescription = o.value(QStringLiteral("resetDescription")).toString();
        // Sanity: don't load obviously bogus entries.
        if (lim.label.isEmpty() || lim.total <= 0) continue;
        snap.limits.append(lim);
    }

    if (snap.limits.isEmpty()) return;
    m_snapshot = snap;
    setState(ProviderState::Active);
    // Note: deliberately not touching m_available — that is set by
    // recheckAvailability() based on whether credentials are present,
    // independent of whether we have cached data.
    qCDebug(aiUsage) << "Provider" << m_name << ": loaded cache from" << cachedAt.toString(Qt::ISODate);
}

void Provider::saveCachedSnapshot() const {
    if (m_snapshot.limits.isEmpty() || !m_snapshot.timestamp.isValid()) return;

    QJsonObject root;
    root.insert(QStringLiteral("timestamp"), m_snapshot.timestamp.toString(Qt::ISODate));

    QJsonArray arr;
    for (const UsageLimit &lim : m_snapshot.limits) {
        QJsonObject o;
        o.insert(QStringLiteral("label"), lim.label);
        o.insert(QStringLiteral("used"), lim.used);
        o.insert(QStringLiteral("total"), lim.total);
        o.insert(QStringLiteral("unit"), lim.unit);
        o.insert(QStringLiteral("resetDescription"), lim.resetDescription);
        arr.append(o);
    }
    root.insert(QStringLiteral("limits"), arr);

    // Lock perms before any content hits disk: same umask race as the
    // credential file (QFile::open with Truncate rewrites the inode under the
    // process umask, so a later setPermissions leaves a 0644 window). Pre-creating
    // with O_CREAT|0600 means the truncated file keeps 0600 the whole time.
    const QString p = cachePath();
    int fd = ::open(QFile::encodeName(p).constData(), O_CREAT | O_WRONLY, 0600);
    if (fd >= 0) {
        ::fchmod(fd, 0600);
        ::close(fd);
    }

    QFile f(p);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        qCWarning(aiUsage) << "Provider" << m_name << ": cannot write cache to" << f.fileName();
        return;
    }
    // Cache may reveal usage patterns even without keys — restrict to owner.
    f.write(QJsonDocument(root).toJson(QJsonDocument::Compact));
}
