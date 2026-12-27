#include "../../ptysession.h"

#include <QSocketNotifier>
#include <QDebug>
#include <QList>

#include <cerrno>
#include <csignal>
#include <cstring>
#include <vector>
#include <unistd.h>
#include <sys/wait.h>
#include <fcntl.h>

#if defined(__linux__)
#include <pty.h>
#include <utmp.h>
#else
// Non-Linux: stub — Claude will report unavailable
#endif

PtySession::PtySession(QObject *parent) : QObject(parent) {}

PtySession::~PtySession() {
    close();
}

bool PtySession::start(const QString &program, const QStringList &args) {
#if !defined(__linux__)
    Q_UNUSED(program);
    Q_UNUSED(args);
    return false;
#else
    close();

    int master = -1;
    int slave = -1;
    if (openpty(&master, &slave, nullptr, nullptr, nullptr) != 0) {
        qWarning() << "PtySession: openpty failed" << strerror(errno);
        return false;
    }

    // Build the argv vector BEFORE fork(). After fork(), the child of a
    // multithreaded process (plasmashell runs the QML scene graph on its own
    // thread) may only call async-signal-safe functions until exec(): Qt
    // containers allocate and can deadlock on another thread's malloc lock.
    QByteArray prog = program.toLocal8Bit();
    QList<QByteArray> argBytes;
    argBytes.reserve(args.size());
    for (const QString &a : args)
        argBytes.append(a.toLocal8Bit());

    std::vector<char *> argv;
    argv.push_back(prog.data());
    for (auto &b : argBytes)
        argv.push_back(b.data());
    argv.push_back(nullptr);

    pid_t pid = fork();
    if (pid < 0) {
        ::close(master);
        ::close(slave);
        return false;
    }

    if (pid == 0) {
        // Child — only async-signal-safe calls until exec().
        setsid();
        ::close(master);
        if (login_tty(slave) != 0) {
            dup2(slave, STDIN_FILENO);
            dup2(slave, STDOUT_FILENO);
            dup2(slave, STDERR_FILENO);
            if (slave > 2) ::close(slave);
        }

        // Close inherited descriptors (sockets, wayland, etc. plasmashell FDs
        // that lack O_CLOEXEC) so they don't leak into the CLI; stdin/stdout/
        // stderr were just re-pointed at the PTY by login_tty().
        for (int fd = 3; fd < 256; ++fd)
            ::close(fd);

        execvp(prog.constData(), argv.data());
        _exit(127);
    }

    // Parent
    ::close(slave);
    m_masterFd = master;
    m_childPid = pid;

    // Non-blocking read
    int flags = fcntl(m_masterFd, F_GETFL, 0);
    fcntl(m_masterFd, F_SETFL, flags | O_NONBLOCK);

    m_readNotifier = new QSocketNotifier(m_masterFd, QSocketNotifier::Read, this);
    connect(m_readNotifier, &QSocketNotifier::activated, this, [this](QSocketDescriptor) {
        onReadyRead();
    });

    return true;
#endif
}

void PtySession::write(const QByteArray &data) {
    if (m_masterFd < 0) return;
    qsizetype written = 0;
    while (written < data.size()) {
        ssize_t n = ::write(m_masterFd, data.constData() + written, size_t(data.size() - written));
        if (n < 0) {
            if (errno == EAGAIN || errno == EINTR) continue;
            break;
        }
        written += n;
    }
}

void PtySession::close() {
    if (m_readNotifier) {
        m_readNotifier->setEnabled(false);
        m_readNotifier->deleteLater();
        m_readNotifier = nullptr;
    }
    if (m_masterFd >= 0) {
        ::close(m_masterFd);
        m_masterFd = -1;
    }
    if (m_childPid > 0) {
        // Escalate SIGTERM → SIGKILL so the child is always reaped, without
        // sleeping: close() runs on plasmashell's GUI thread, and the previous
        // "SIGTERM, then poll every 10 ms for 200 ms" grace period froze the
        // whole desktop shell for up to a fifth of a second on every probe.
        // Closing the PTY master above already sent SIGHUP, so a well-behaved
        // child is usually gone by the first WNOHANG; anything still alive gets
        // SIGKILL, whose blocking reap costs only scheduler latency.
        kill(m_childPid, SIGTERM);
        int status = 0;
        if (waitpid(m_childPid, &status, WNOHANG) != m_childPid) {
            kill(m_childPid, SIGKILL);
            waitpid(m_childPid, &status, 0); // blocking reap of a killed child
        }
        m_childPid = -1;
    }
}

bool PtySession::isRunning() const {
    return m_childPid > 0 && m_masterFd >= 0;
}

void PtySession::onReadyRead() {
    if (m_masterFd < 0) return;
    char buf[4096];
    for (;;) {
        ssize_t n = ::read(m_masterFd, buf, sizeof(buf));
        if (n > 0) {
            emit dataRead(QByteArray(buf, int(n)));
            continue;
        }
        if (n == 0) {
            onChildExited();
            return;
        }
        if (errno == EAGAIN || errno == EWOULDBLOCK)
            break;
        if (errno == EIO) {
            onChildExited();
            return;
        }
        break;
    }

    // Check if child exited
    if (m_childPid > 0) {
        int status = 0;
        pid_t r = waitpid(m_childPid, &status, WNOHANG);
        if (r == m_childPid)
            onChildExited();
    }
}

void PtySession::onChildExited() {
    int code = 0;
    if (m_childPid > 0) {
        int status = 0;
        waitpid(m_childPid, &status, WNOHANG);
        if (WIFEXITED(status))
            code = WEXITSTATUS(status);
        m_childPid = -1;
    }
    if (m_readNotifier) {
        m_readNotifier->setEnabled(false);
        m_readNotifier->deleteLater();
        m_readNotifier = nullptr;
    }
    if (m_masterFd >= 0) {
        ::close(m_masterFd);
        m_masterFd = -1;
    }
    emit processExited(code);
}
