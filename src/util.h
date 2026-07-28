#pragma once

#include <QString>
#include <QStringList>
#include <QStandardPaths>
#include <QDir>
#include <QFile>
#include <QDateTime>
#include <QFileInfo>

#include <sys/stat.h>
#include <unistd.h>

/// Checks that an executable is safe to run: must be a regular file owned by
/// the current user or root, not writable by group/other, and its parent
/// directory must also not be writable by group/other. Mitigates PATH
/// hijacking from world-writable directories on shared systems.
inline bool isExecutableSafe(const QString &path) {
    const QByteArray bytes = path.toLocal8Bit();
    struct stat st;
    if (::stat(bytes.constData(), &st) != 0)
        return false;
    if (!S_ISREG(st.st_mode))
        return false;
    // Must be owned by current user or root
    if (st.st_uid != ::getuid() && st.st_uid != 0)
        return false;
    // File must not be writable by group or other
    if (st.st_mode & (S_IWGRP | S_IWOTH))
        return false;
    // Parent directory must not be writable by group or other
    QFileInfo fi(path);
    const QByteArray parentBytes = fi.dir().absolutePath().toLocal8Bit();
    struct stat parentSt;
    if (::stat(parentBytes.constData(), &parentSt) != 0)
        return false;
    if (parentSt.st_mode & (S_IWGRP | S_IWOTH))
        return false;
    return true;
}

inline QString findExecutableExtra(const QString &name, const QStringList &extraDirs = {}) {
    QString p = QStandardPaths::findExecutable(name);
    if (!p.isEmpty() && isExecutableSafe(p))
        return p;
    QStringList dirs = extraDirs;
    dirs << (QDir::homePath() + "/.local/bin")
         << (QDir::homePath() + "/.npm-global/bin")
         << (QDir::homePath() + "/.npm/bin")
         << (QDir::homePath() + "/.opencode/bin")
         << QStringLiteral("/usr/local/bin")
         << QStringLiteral("/opt/homebrew/bin");
    QString found = QStandardPaths::findExecutable(name, dirs);
    if (!found.isEmpty() && isExecutableSafe(found))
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
