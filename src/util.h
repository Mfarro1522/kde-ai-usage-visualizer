#pragma once

#include <QString>
#include <QStringList>
#include <QStandardPaths>
#include <QDir>
#include <QFile>
#include <QDateTime>

inline QString findExecutableExtra(const QString &name, const QStringList &extraDirs = {}) {
    QString p = QStandardPaths::findExecutable(name);
    if (!p.isEmpty()) return p;
    QStringList dirs = extraDirs;
    dirs << (QDir::homePath() + "/.local/bin")
         << (QDir::homePath() + "/.npm-global/bin")
         << (QDir::homePath() + "/.npm/bin")
         << (QDir::homePath() + "/.opencode/bin")
         << QStringLiteral("/usr/local/bin")
         << QStringLiteral("/opt/homebrew/bin");
    return QStandardPaths::findExecutable(name, dirs);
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
