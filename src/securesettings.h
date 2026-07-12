#pragma once

#include <QSettings>
#include <QFile>
#include <QDir>
#include <QFileInfo>

#include <sys/stat.h>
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
                QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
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

/// Read a value from the credential config.
inline QString value(const QString &key) {
    QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
    return s.value(key).toString();
}

/// Read a value with a default.
inline QString value(const QString &key, const QString &defaultValue) {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
        return s.value(key, defaultValue).toString();
    }

    /// Read a bool value with a default.
    inline bool valueBool(const QString &key, bool defaultValue = true) {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
        return s.value(key, defaultValue).toBool();
    }

/// Check if a key exists.
inline bool contains(const QString &key) {
    QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
    s.sync();
    return s.contains(key);
}

/// Write a value and immediately lock the file to 0600.
/// The QSettings object is fully destroyed (closing the inner scope)
/// BEFORE lockdown() runs, so the base destructor cannot reset permissions.
inline void setValue(const QString &key, const QString &value) {
    {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
        s.setValue(key, value);
        s.sync();
    } // QSettings fully destroyed here
    lockdown();
}

/// Write a value (bool overload).
inline void setValue(const QString &key, bool value) {
    {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
        s.setValue(key, value);
        s.sync();
    }
    lockdown();
}

/// Force a re-read from disk (marks as clean) then lockdown.
inline void sync() {
    {
        QSettings s(QSettings::NativeFormat, QSettings::UserScope,
                    QStringLiteral("kde-cuotas"), QStringLiteral("plasmoid"));
        s.sync();
    }
    lockdown();
}

} // namespace SecureSettings