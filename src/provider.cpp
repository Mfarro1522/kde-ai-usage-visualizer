#include "provider.h"

#include <QFile>
#include <QDir>
#include <QStandardPaths>
#include <QCoreApplication>

Provider::Provider(const QString &name, QObject *parent)
    : QObject(parent), m_name(name) {}

QString Provider::displayName() const {
    return m_name; // displayName == name for now; could be remapped per provider
}

QString Provider::brandIconPath() const {
    // Search a few likely places for a brand asset, similar to the old IconRenderer.
    QString slug = m_name.toLower();
    slug.replace(".", "");
    QStringList candidates = {
        QStringLiteral("%1-dark.svg").arg(slug),
        QStringLiteral("%1-dark.png").arg(slug),
        QStringLiteral("%1.svg").arg(slug),
        QStringLiteral("%1.png").arg(slug),
    };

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
    // Default fall-back (coral red). Subclasses override.
    return m_accent;
}

QList<UsageLimit> Provider::limits() const {
    return m_snapshot.limits;
}

void Provider::setSnapshot(const UsageSnapshot &snap) {
    m_snapshot = snap;
    setState(ProviderState::Active);
    emit dataChanged();
    emit changed();
}

void Provider::setState(ProviderState s) {
    if (m_state == s) return;
    m_state = s;
    emit stateChanged();
    emit changed();
}