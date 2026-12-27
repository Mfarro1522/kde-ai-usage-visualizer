#pragma once

#include <QSettings>
#include <QFileInfo>

#include "platform/platform.h"

/// Secure credential storage for the plasmoid.
///
/// QSettings rewrites the config file in its base destructor, so chmod-ing
/// inside a subclass destructor is futile — the base destructor runs last
/// and resets permissions to the process umask (typically 022 → 644).
///
/// Instead, this file provides free-standing functions that create a
/// QSettings, perform the read/write, destroy it, and THEN chmod the file
/// to 0600. The directory is also locked to 0700.
///
/// Where the file lives and how a secret is encoded in it is decided by
/// Platform (0600 file on Linux, DPAPI-encrypted values on Windows).
namespace SecureSettings {

/// Returns the path to the credential config file.
inline QString path() {
    return Platform::openCredentialStore()->fileName();
}

/// Pin owner-only permissions on the config file and its parent dir.
/// Call AFTER any QSettings object that touched the file is destroyed.
inline void lockdown() {
    const QString p = path();
    if (!p.isEmpty())
        Platform::lockdownFile(p);
}

/// Create (if needed) and lock the file to 0600 + its dir to 0700 BEFORE any
/// write. QSettings rewrites the file via rename: pre-setting the mode means
/// the replaced file keeps 0600 the whole time — there is no umask window
/// (typically 0644) between QSettings::sync() and a later chmod. Idempotent.
inline void ensureLockedFile() {
    const QString p = path();
    if (p.isEmpty()) return;
    Platform::ensurePrivateDir(QFileInfo(p).absolutePath());
    Platform::ensurePrivateFile(p);
}

/// Read a value from the credential config.
inline QString value(const QString &key, const QString &defaultValue = {}) {
    const auto s = Platform::openCredentialStore();
    return Platform::unprotectSecret(s->value(key, defaultValue).toString());
}

/// Read a bool value with a default.
inline bool valueBool(const QString &key, bool defaultValue = true) {
    return Platform::openCredentialStore()->value(key, defaultValue).toBool();
}

/// Check if a key exists.
inline bool contains(const QString &key) {
    const auto s = Platform::openCredentialStore();
    s->sync();
    return s->contains(key);
}

/// Write a value, leaving the file locked at 0600.
/// ensureLockedFile() runs BEFORE the QSettings scope, so when QSettings
/// rewrites the file (via rename) the new file is created inside a directory
/// whose umask effect is already neutralised — there is no 0644 window.
inline void setValue(const QString &key, const QString &value) {
    ensureLockedFile();
    {
        const auto s = Platform::openCredentialStore();
        s->setValue(key, Platform::protectSecret(value));
        s->sync();
    } // QSettings fully destroyed here
    lockdown();
}

/// Write a value (bool overload).
inline void setValue(const QString &key, bool value) {
    ensureLockedFile();
    {
        const auto s = Platform::openCredentialStore();
        s->setValue(key, value);
        s->sync();
    }
    lockdown();
}

/// Force a re-read from disk (marks as clean).
/// Reads must NOT chmod (ARQ-11): the file already lives at 0600 because every
/// write pre-locks it, so a redundant chmod here would only add noise per
/// refresh cycle (~18 calls per refreshAll).
inline void sync() {
    Platform::openCredentialStore()->sync();
}

} // namespace SecureSettings
