#include "provider.h"

#include <QFile>
#include <QDir>
#include <QStandardPaths>
#include <QCoreApplication>
#include <QSettings>

Provider::Provider(const QString &name, QObject *parent)
    : QObject(parent), m_name(name)
{
    // Default enable: true unless user disabled (provider_enabled_<slug>)
    QString slug = name.toLower();
    slug.replace(QLatin1Char('.'), QLatin1String());
    slug.replace(QLatin1Char(' '), QLatin1String("_"));
    const QString key = QStringLiteral("provider_enabled_%1").arg(slug);
    QSettings s(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
    if (s.contains(key))
        m_enabled = s.value(key, true).toBool();
}

QString Provider::displayName() const {
    return m_name;
}

QString Provider::brandIconPath() const {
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
        candidates << QStringLiteral("%1-dark.svg").arg(s)
                   << QStringLiteral("%1-dark.png").arg(s)
                   << QStringLiteral("%1-color-dark.svg").arg(s)
                   << QStringLiteral("%1-color-dark.png").arg(s)
                   << QStringLiteral("%1-color.svg").arg(s)
                   << QStringLiteral("%1-color.png").arg(s)
                   << QStringLiteral("%1.svg").arg(s)
                   << QStringLiteral("%1.png").arg(s);
    }

    QStringList roots;
    QDir binDir(QCoreApplication::applicationDirPath());
    roots << binDir.absoluteFilePath("../resources");
    roots << binDir.absoluteFilePath("../share/plasma/plasmoids/org.kde.cuotas/resources");
    roots << binDir.absoluteFilePath("resources");
    QString dataHome = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    roots << dataHome + "/plasma/plasmoids/org.kde.cuotas/resources";
    roots << QStringLiteral("/usr/share/plasma/plasmoids/org.kde.cuotas/resources");
    roots << QStringLiteral("/usr/local/share/plasma/plasmoids/org.kde.cuotas/resources");
    const QStringList dataRoots = QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation);
    for (const QString &dr : dataRoots)
        roots << dr + "/plasma/plasmoids/org.kde.cuotas/resources";

    for (const QString &root : roots) {
        QDir d(root);
        if (!d.exists()) continue;
        for (const QString &c : candidates) {
            QString p = d.absoluteFilePath(c);
            if (QFile::exists(p)) return p;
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
        QString slug = m_name.toLower();
        slug.replace(QLatin1Char('.'), QLatin1String());
        slug.replace(QLatin1Char(' '), QLatin1String("_"));
        QSettings s(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
        s.setValue(QStringLiteral("provider_enabled_%1").arg(slug), on);
        s.sync();
        return;
    }
    m_enabled = on;
    QString slug = m_name.toLower();
    slug.replace(QLatin1Char('.'), QLatin1String());
    slug.replace(QLatin1Char(' '), QLatin1String("_"));
    QSettings s(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
    s.setValue(QStringLiteral("provider_enabled_%1").arg(slug), on);
    s.sync();
    emit enabledChanged();
    emit changed();
}

void Provider::reloadEnabledFromSettings() {
    QString slug = m_name.toLower();
    slug.replace(QLatin1Char('.'), QLatin1String());
    slug.replace(QLatin1Char(' '), QLatin1String("_"));
    const QString key = QStringLiteral("provider_enabled_%1").arg(slug);
    QSettings s(QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
    // Force re-read from disk (Settings dialog writes in another process)
    s.sync();
    if (!s.contains(key))
        return;
    const bool on = s.value(key, true).toBool();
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
    emit dataChanged();
    emit changed();
}

void Provider::setState(ProviderState s) {
    if (m_state == s) return;
    m_state = s;
    emit stateChanged();
    emit changed();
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
