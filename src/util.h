#pragma once

#include <QString>
#include <QStringList>
#include <QStandardPaths>
#include <QDir>
#include <QFile>
#include <QDateTime>
#include <QFileInfo>

#include "platform/platform.h"

/// Locate a CLI on PATH, then in `extraDirs` and the per-OS fallback directories.
/// Rejects anything Platform::isExecutableSafe() does not trust.
inline QString findExecutableExtra(const QString &name, const QStringList &extraDirs = {}) {
    QString p = QStandardPaths::findExecutable(name);
    if (!p.isEmpty() && Platform::isExecutableSafe(p))
        return p;
    QStringList dirs = extraDirs;
    dirs << Platform::extraExecutableDirs();
    QString found = QStandardPaths::findExecutable(name, dirs);
    if (!found.isEmpty() && Platform::isExecutableSafe(found))
        return found;
    return {};
}

inline QString formatResetFromSecs(qint64 secsLeft) {
    if (secsLeft <= 0) return QStringLiteral("Resets soon");
    int days = int(secsLeft / 86400);
    int hours = int((secsLeft % 86400) / 3600);
    int mins = int((secsLeft % 3600) / 60);
    if (days > 0) return QStringLiteral("Resets in %1d %2h").arg(days).arg(hours);
    if (hours > 0) return QStringLiteral("Resets in %1h %2m").arg(hours).arg(mins);
    return QStringLiteral("Resets in %1m").arg(mins);
}

inline QString formatResetFromIso(const QString &iso) {
    QDateTime dt = QDateTime::fromString(iso, Qt::ISODate);
    if (!dt.isValid())
        dt = QDateTime::fromString(iso, Qt::ISODateWithMs);
    if (!dt.isValid()) return {};
    return formatResetFromSecs(QDateTime::currentDateTimeUtc().secsTo(dt.toUTC()));
}

inline bool fileExists(const QString &path) {
    return QFile::exists(path);
}

/// Build the canonical provider slug: lowercase, dots stripped, spaces → '_'.
/// "Z.ai" → "zai", "Claude Code" → "claude_code". Shared by Provider
/// (enabled-flag keys, cache paths) and ProviderRegistry. NOTE: this is NOT
/// the same transform as brandIconPathForTheme(), which drops spaces entirely
/// (no underscore) for icon filenames — see Provider::brandIconPathForTheme.
inline QString slugForProvider(QString name) {
    name = name.toLower();
    name.replace(QLatin1Char('.'), QLatin1String());
    name.replace(QLatin1Char(' '), QLatin1String("_"));
    return name;
}
