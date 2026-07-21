#include "provider.h"

#include <QFile>
#include <QDir>
#include <QStandardPaths>
#include <QCoreApplication>

#include "securesettings.h"

Provider::Provider(const QString &name, QObject *parent)
    : QObject(parent), m_name(name)
{
    // Default enable: true unless user disabled (provider_enabled_<slug>)
    QString slug = name.toLower();
    slug.replace(QLatin1Char('.'), QLatin1String());
    slug.replace(QLatin1Char(' '), QLatin1String("_"));
    const QString key = QStringLiteral("provider_enabled_%1").arg(slug);
    if (SecureSettings::contains(key))
        m_enabled = SecureSettings::valueBool(key, true);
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
    roots << binDir.absoluteFilePath("../share/plasma/plasmoids/io.github.Mfarro1522.aiusage/resources");
    roots << binDir.absoluteFilePath("resources");
    QString dataHome = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    roots << dataHome + "/plasma/plasmoids/io.github.Mfarro1522.aiusage/resources";
    roots << QStringLiteral("/usr/share/plasma/plasmoids/io.github.Mfarro1522.aiusage/resources");
    roots << QStringLiteral("/usr/local/share/plasma/plasmoids/io.github.Mfarro1522.aiusage/resources");
    const QStringList dataRoots = QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation);
    for (const QString &dr : dataRoots)
        roots << dr + "/plasma/plasmoids/io.github.Mfarro1522.aiusage/resources";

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
        SecureSettings::setValue(QStringLiteral("provider_enabled_%1").arg(slug), on);
        return;
    }
    m_enabled = on;
    QString slug = m_name.toLower();
    slug.replace(QLatin1Char('.'), QLatin1String());
    slug.replace(QLatin1Char(' '), QLatin1String("_"));
    SecureSettings::setValue(QStringLiteral("provider_enabled_%1").arg(slug), on);
    emit enabledChanged();
    emit changed();
}

void Provider::reloadEnabledFromSettings() {
    QString slug = m_name.toLower();
    slug.replace(QLatin1Char('.'), QLatin1String());
    slug.replace(QLatin1Char(' '), QLatin1String("_"));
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
