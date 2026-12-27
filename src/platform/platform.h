#pragma once

#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>

#include <functional>
#include <memory>

QT_BEGIN_NAMESPACE
class QSettings;
QT_END_NAMESPACE

/// Everything the shared backend needs from the operating system.
///
/// There is exactly one implementation per OS and CMake compiles only one:
///   src/platform/linux/platform_linux.cpp      (KDE Plasma plasmoid)
///   src/platform/windows/platform_windows.cpp  (Windows tray app)
///
/// Rule: src/*.cpp and src/*.h stay free of <unistd.h>, <windows.h> and
/// `#ifdef Q_OS_*`. When a provider needs something OS-specific, add it here and
/// implement it on BOTH sides. See AGENTS.md.
///
/// PtySession (src/ptysession.h) follows the same pattern: one header, one
/// ptysession.cpp per platform directory.
namespace Platform {

/// True when `path` is a regular executable that other local users cannot
/// replace. Mitigates PATH hijacking from world-writable directories.
bool isExecutableSafe(const QString &path);

/// Directories searched for CLIs in addition to PATH.
QStringList extraExecutableDirs();

/// Create (if needed) a directory only the current user can access.
void ensurePrivateDir(const QString &path);

/// Create (if needed) a file only the current user can access, BEFORE content
/// is written to it. Existing content is preserved.
void ensurePrivateFile(const QString &path);

/// Re-apply owner-only permissions after QSettings rewrote the file.
void lockdownFile(const QString &path);

/// Open the credential store. Linux: ~/.config/aiusage/plasmoid.conf.
/// Windows: %LOCALAPPDATA%/aiusage/credentials/plasmoid.ini.
std::unique_ptr<QSettings> openCredentialStore();

/// Transform a secret on its way to / from the credential store.
/// Linux: identity (the file is 0600). Windows: DPAPI, bound to the user.
QString protectSecret(const QString &plain);
QString unprotectSecret(const QString &stored);

/// List running processes, one "PID COMMAND LINE" string per entry. The callback
/// is always asynchronous and is dropped if `context` is destroyed first.
/// ok == false means that the listing itself failed.
using ProcessListCallback = std::function<void(bool ok, const QStringList &lines)>;
void listProcesses(QObject *context, ProcessListCallback callback);

/// List the TCP ports a process listens on (ascending). Same callback contract.
/// supported == false means that the tool needed for it is not installed.
using PortListCallback = std::function<void(bool supported, const QList<int> &ports)>;
void listListeningPorts(QObject *context, qint64 pid, PortListCallback callback);

/// Whether this copy was put in place by the quick installer (install.sh /
/// install.ps1 of the repository root), which can then also update it.
bool canRunUpdater();

/// Run that installer in update mode. It outlives this process, because it
/// restarts it; the callback only fires if we are still here when it ends.
void runUpdater(QObject *context, std::function<void(bool ok)> callback);

} // namespace Platform
