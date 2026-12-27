// Linux implementation of Platform. See ../platform.h for the contract.

#include "../platform.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>

#include <algorithm>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace Platform {

bool isExecutableSafe(const QString &path) {
    // Must be a regular file owned by the current user or root, not writable
    // by group/other, in a directory that is not writable by group/other.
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

QStringList extraExecutableDirs() {
    return {
        QDir::homePath() + QStringLiteral("/.local/bin"),
        QDir::homePath() + QStringLiteral("/.npm-global/bin"),
        QDir::homePath() + QStringLiteral("/.npm/bin"),
        QDir::homePath() + QStringLiteral("/.opencode/bin"),
        QStringLiteral("/usr/local/bin"),
        QStringLiteral("/opt/homebrew/bin"),
    };
}

void ensurePrivateDir(const QString &path) {
    QDir().mkpath(path);
    ::chmod(QFile::encodeName(path).constData(), 0700);
}

void ensurePrivateFile(const QString &path) {
    // O_CREAT|O_WRONLY with mode 0600: creates the file locked if absent,
    // or opens the existing one without changing content. fchmod then pins
    // 0600 even if the file pre-existed with looser bits.
    int fd = ::open(QFile::encodeName(path).constData(), O_CREAT | O_WRONLY, 0600);
    if (fd >= 0) {
        ::fchmod(fd, 0600);
        ::close(fd);
    }
}

void lockdownFile(const QString &path) {
    // Directory: rwx------
    QDir dir = QFileInfo(path).dir();
    if (dir.exists()) {
        QFile d(dir.absolutePath());
        d.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    }
    // File: rw-------
    QFile f(path);
    if (f.exists())
        f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
}

std::unique_ptr<QSettings> openCredentialStore() {
    // ~/.config/aiusage/plasmoid.conf
    return std::make_unique<QSettings>(QSettings::NativeFormat, QSettings::UserScope,
                                       QStringLiteral("aiusage"), QStringLiteral("plasmoid"));
}

QString protectSecret(const QString &plain) { return plain; }
QString unprotectSecret(const QString &stored) { return stored; }

void listProcesses(QObject *context, ProcessListCallback callback) {
    auto *ps = new QProcess(context);
    QObject::connect(ps, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                     context, [ps, callback](int, QProcess::ExitStatus status) {
        ps->deleteLater();
        const QString out = QString::fromUtf8(ps->readAllStandardOutput());
        callback(status == QProcess::NormalExit, out.split(QLatin1Char('\n')));
    });
    ps->start(QStringLiteral("ps"),
              {QStringLiteral("-ax"), QStringLiteral("-o"), QStringLiteral("pid=,command=")});
}

static QList<int> parseLsofOutput(const QString &output) {
    QList<int> ports;
    static const QRegularExpression portRx(QStringLiteral(R"(:(\d+)\s+\(LISTEN\))"));
    for (const QString &line : output.split(QLatin1Char('\n'))) {
        const auto m = portRx.match(line);
        if (m.hasMatch()) {
            const int p = m.captured(1).toInt();
            if (p > 0 && !ports.contains(p))
                ports.append(p);
        }
    }
    std::sort(ports.begin(), ports.end());
    return ports;
}

void listListeningPorts(QObject *context, qint64 pid, PortListCallback callback) {
    // Same lookup rules as findExecutableExtra() in util.h.
    QString lsof = QStandardPaths::findExecutable(QStringLiteral("lsof"));
    if (lsof.isEmpty() || !isExecutableSafe(lsof)) {
        lsof = QStandardPaths::findExecutable(QStringLiteral("lsof"), extraExecutableDirs());
        if (!lsof.isEmpty() && !isExecutableSafe(lsof))
            lsof.clear();
    }
    if (lsof.isEmpty()) {
        QMetaObject::invokeMethod(context, [callback]() { callback(false, {}); },
                                  Qt::QueuedConnection);
        return;
    }

    auto *lp = new QProcess(context);
    QObject::connect(lp, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                     context, [lp, callback](int, QProcess::ExitStatus) {
        lp->deleteLater();
        callback(true, parseLsofOutput(QString::fromUtf8(lp->readAllStandardOutput())));
    });
    lp->start(lsof, {QStringLiteral("-nP"), QStringLiteral("-iTCP"),
                     QStringLiteral("-sTCP:LISTEN"), QStringLiteral("-a"),
                     QStringLiteral("-p"), QString::number(pid)});
}

// Written by install.sh.
static QString updaterScript() {
    return QDir::homePath() + QStringLiteral("/.local/share/aiusage/updater/install.sh");
}

bool canRunUpdater() {
    return QFile::exists(updaterScript());
}

void runUpdater(QObject *context, std::function<void(bool ok)> callback) {
    // The script ends by restarting plasma-plasmashell.service, and systemd then
    // kills everything in that service's cgroup: us and all our children. A
    // transient unit of its own keeps the script alive. --wait makes systemd-run
    // return the script's exit code.
    QString program = QStandardPaths::findExecutable(QStringLiteral("systemd-run"));
    QStringList args;
    if (!program.isEmpty()) {
        args << QStringLiteral("--user") << QStringLiteral("--wait") << QStringLiteral("--collect")
             << QStringLiteral("--quiet") << QStringLiteral("--unit=aiusage-update")
             // Without the service, the script starts plasmashell itself; do not kill
             // that one when the script ends.
             << QStringLiteral("--property=KillMode=process");
        // is_graphical_session() in the restart script looks at these.
        for (const char *name : {"DISPLAY", "WAYLAND_DISPLAY", "AIUSAGE_RELEASES_URL"}) {
            if (qEnvironmentVariableIsSet(name))
                args << QStringLiteral("--setenv=%1=%2").arg(QLatin1String(name),
                                                             qEnvironmentVariable(name));
        }
    } else {
        program = QStandardPaths::findExecutable(QStringLiteral("setsid"));
        if (program.isEmpty())
            program = QStringLiteral("/usr/bin/env");
    }
    args << updaterScript() << QStringLiteral("--update");

    // No parent and never deleted while running: ~QProcess() kills the child.
    auto *process = new QProcess;
    process->setStandardOutputFile(QProcess::nullDevice());
    process->setStandardErrorFile(QProcess::nullDevice());
    QObject::connect(process, &QProcess::finished, process, &QObject::deleteLater);
    QObject::connect(process, &QProcess::finished, context,
                     [callback](int code, QProcess::ExitStatus status) {
        callback(status == QProcess::NormalExit && code == 0);
    });
    QObject::connect(process, &QProcess::errorOccurred, context,
                     [callback, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            process->deleteLater();
            callback(false);
        }
    });
    process->start(program, args);
}

} // namespace Platform
