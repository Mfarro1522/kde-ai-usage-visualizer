#pragma once

#include <QSettings>
#include <QFile>
#include <QDir>
#include <QFileInfo>

#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>

/// Secure credential storage for the plasmoid.
///
/// QSettings rewrites the config file in its base destructor, so chmod-ing
/// inside a subclass destructor is futile — the base destructor runs last
/// and resets permissions to the process umask (typically 022 → 644).
///
/// Instead, this file provides free-standing functions that create a
/// QSettings, perform the read/write, destroy it, and THEN chmod the file
/// to 0600. The directory is also locked to 0700.
namespace SecureSettings {

/// Returns the path to the credential config file.
inline QString path() {
    QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
    return s.fileName();
}

/// Chmod the config file to 0600 and its parent dir to 0700.
/// Call AFTER any QSettings object that touched the file is destroyed.
inline void lockdown() {
    const QString p = path();
    if (p.isEmpty()) return;

    // Directory: rwx------
    QFileInfo fi(p);
    QDir dir = fi.dir();
    if (dir.exists()) {
        QFile d(dir.absolutePath());
        d.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    }

    // File: rw-------
    QFile f(p);
    if (f.exists())
        f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
}

/// Create (if needed) and lock the file to 0600 + its dir to 0700 BEFORE any
/// write. QSettings rewrites the file via rename: pre-setting the mode means
/// the replaced file keeps 0600 the whole time — there is no umask window
/// (typically 0644) between QSettings::sync() and a later chmod. Idempotent.
inline void ensureLockedFile() {
    const QString p = path();
    if (p.isEmpty()) return;
    const QString dirPath = QFileInfo(p).absolutePath();
    QDir().mkpath(dirPath);
    const QByteArray dirBytes = QFile::encodeName(dirPath);
    ::chmod(dirBytes.constData(), 0700);
    const QByteArray fileBytes = QFile::encodeName(p);
    // O_CREAT|O_WRONLY with mode 0600: creates the file locked if absent,
    // or opens the existing one without changing content. fchmod then pins
    // 0600 even if the file pre-existed with looser bits.
    int fd = ::open(fileBytes.constData(), O_CREAT | O_WRONLY, 0600);
    if (fd >= 0) {
        ::fchmod(fd, 0600);
        ::close(fd);
    }
}

/// Read a value from the credential config.
inline QString value(const QString &key) {
    QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
    return s.value(key).toString();
}

/// Read a value with a default.
inline QString value(const QString &key, const QString &defaultValue) {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
        return s.value(key, defaultValue).toString();
    }

    /// Read a bool value with a default.
    inline bool valueBool(const QString &key, bool defaultValue = true) {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
        return s.value(key, defaultValue).toBool();
    }

/// Check if a key exists.
inline bool contains(const QString &key) {
    QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
    s.sync();
    return s.contains(key);
}

/// Write a value, leaving the file locked at 0600.
/// ensureLockedFile() runs BEFORE the QSettings scope, so when QSettings
/// rewrites the file (via rename) the new file is created inside a directory
/// whose umask effect is already neutralised — there is no 0644 window.
inline void setValue(const QString &key, const QString &value) {
    ensureLockedFile();
    {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
        s.setValue(key, value);
        s.sync();
    } // QSettings fully destroyed here
    lockdown();
}

/// Write a value (bool overload).
inline void setValue(const QString &key, bool value) {
    ensureLockedFile();
    {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
        s.setValue(key, value);
        s.sync();
    }
    lockdown();
}

/// Force a re-read from disk (marks as clean).
/// Reads must NOT chmod (ARQ-11): the file already lives at 0600 because every
/// write pre-locks it, so a redundant chmod here would only add noise per
/// refresh cycle (~18 calls per refreshAll).
inline void sync() {
    QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
    s.sync();
}

} // namespace SecureSettings