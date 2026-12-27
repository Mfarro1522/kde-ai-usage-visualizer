// Windows implementation of PtySession on top of ConPTY (Windows 10 1809+).
//
// ConPTY only offers blocking pipes, so a reader thread forwards output to the
// GUI thread through queued invocations. Each start() gets its own Session
// object, which owns every handle; a stale session can never touch a new one.

#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#include <windows.h>

#include "../../ptysession.h"

#include <QDebug>
#include <QDir>
#include <QTimer>

#include <memory>
#include <thread>
#include <vector>

namespace {

/// CommandLineToArgvW-compatible quoting.
QString quoteArg(const QString &arg) {
    if (!arg.isEmpty() && !arg.contains(QLatin1Char(' ')) && !arg.contains(QLatin1Char('\t'))
        && !arg.contains(QLatin1Char('"')))
        return arg;
    QString out = QStringLiteral("\"");
    int slashes = 0;
    for (const QChar c : arg) {
        if (c == QLatin1Char('\\')) {
            ++slashes;
            continue;
        }
        out += QString(c == QLatin1Char('"') ? slashes * 2 + 1 : slashes, QLatin1Char('\\'));
        slashes = 0;
        out += c;
    }
    out += QString(slashes * 2, QLatin1Char('\\'));
    return out + QLatin1Char('"');
}

} // namespace

struct PtySessionPrivate {
    HPCON console = nullptr;
    HANDLE inputWrite = nullptr;
    HANDLE outputRead = nullptr;
    HANDLE process = nullptr;
    HANDLE job = nullptr;
    std::thread reader;
    QTimer exitWatch;

    ~PtySessionPrivate() {
        // The job kills the CLI together with anything it spawned.
        if (job)
            CloseHandle(job);
        if (process)
            TerminateProcess(process, 1);
        if (inputWrite)
            CloseHandle(inputWrite);
        // Before Windows 11 24H2 ClosePseudoConsole() blocks until the output
        // pipe is drained, so the reader must still be running here. It then
        // sees a broken pipe and ends.
        if (console)
            ClosePseudoConsole(console);
        if (reader.joinable())
            reader.join();
        if (outputRead)
            CloseHandle(outputRead);
        if (process)
            CloseHandle(process);
    }
};

PtySession::PtySession(QObject *parent) : QObject(parent) {}

PtySession::~PtySession() {
    close();
}

bool PtySession::start(const QString &program, const QStringList &args) {
    close();

    auto s = std::make_unique<PtySessionPrivate>();
    HANDLE inputRead = nullptr;
    HANDLE outputWrite = nullptr;
    const bool pipes = CreatePipe(&inputRead, &s->inputWrite, nullptr, 0)
                    && CreatePipe(&s->outputRead, &outputWrite, nullptr, 0);
    HRESULT hr = E_FAIL;
    if (pipes)
        hr = CreatePseudoConsole(COORD{120, 40}, inputRead, outputWrite, 0, &s->console);
    // The pseudo console duplicated its ends.
    if (inputRead) CloseHandle(inputRead);
    if (outputWrite) CloseHandle(outputWrite);
    if (FAILED(hr)) {
        s->console = nullptr;
        qWarning() << "PtySession: CreatePseudoConsole failed" << Qt::hex << quint32(hr);
        return false;
    }

    SIZE_T attrSize = 0;
    InitializeProcThreadAttributeList(nullptr, 1, 0, &attrSize);
    std::vector<BYTE> attrBuf(attrSize);
    auto *attrs = reinterpret_cast<LPPROC_THREAD_ATTRIBUTE_LIST>(attrBuf.data());
    if (!InitializeProcThreadAttributeList(attrs, 1, 0, &attrSize))
        return false;
    bool ok = UpdateProcThreadAttribute(attrs, 0, PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE,
                                        s->console, sizeof(HPCON), nullptr, nullptr);

    STARTUPINFOEXW si{};
    si.StartupInfo.cb = sizeof(si);
    // Without this the child inherits our own std handles when we have any
    // (e.g. started from a terminal) and bypasses the pseudo console.
    si.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
    si.lpAttributeList = attrs;

    QStringList parts{quoteArg(QDir::toNativeSeparators(program))};
    for (const QString &a : args)
        parts << quoteArg(a);
    std::wstring commandLine = parts.join(QLatin1Char(' ')).toStdWString();

    PROCESS_INFORMATION pi{};
    ok = ok && CreateProcessW(nullptr, commandLine.data(), nullptr, nullptr, FALSE,
                              EXTENDED_STARTUPINFO_PRESENT | CREATE_SUSPENDED, nullptr, nullptr,
                              &si.StartupInfo, &pi);
    const DWORD error = GetLastError();
    DeleteProcThreadAttributeList(attrs);
    if (!ok) {
        qWarning() << "PtySession: could not start" << program << "error" << error;
        return false;
    }
    s->process = pi.hProcess;

    s->job = CreateJobObjectW(nullptr, nullptr);
    if (s->job) {
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits{};
        limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        SetInformationJobObject(s->job, JobObjectExtendedLimitInformation, &limits, sizeof(limits));
        AssignProcessToJobObject(s->job, pi.hProcess);
    }
    ResumeThread(pi.hThread);
    CloseHandle(pi.hThread);

    m_childPid = int(pi.dwProcessId);
    d = s.release();

    // Queued calls carry the pid, so output of a closed session is ignored.
    const int pid = m_childPid;
    d->reader = std::thread([this, pid, pipe = d->outputRead]() {
        char buf[4096];
        DWORD n = 0;
        while (ReadFile(pipe, buf, sizeof(buf), &n, nullptr) && n > 0) {
            const QByteArray chunk(buf, int(n));
            QMetaObject::invokeMethod(this, [this, pid, chunk]() {
                if (m_childPid == pid)
                    emit dataRead(chunk);
            }, Qt::QueuedConnection);
        }
    });

    // The output pipe stays open after the child exits (conhost owns it), so
    // the exit itself has to be watched separately.
    // Queued: onChildExited() deletes the timer that triggers it.
    connect(&d->exitWatch, &QTimer::timeout, this, &PtySession::onChildExited,
            Qt::QueuedConnection);
    d->exitWatch.start(200);
    return true;
}

void PtySession::write(const QByteArray &data) {
    if (!d) return;
    DWORD done = 0;
    qsizetype written = 0;
    while (written < data.size()
           && WriteFile(d->inputWrite, data.constData() + written,
                        DWORD(data.size() - written), &done, nullptr))
        written += done;
}

void PtySession::close() {
    m_childPid = -1; // queued chunks of this session are dropped from here on
    delete d;
    d = nullptr;
}

bool PtySession::isRunning() const {
    return d && m_childPid > 0;
}

void PtySession::onReadyRead() {}

void PtySession::onChildExited() {
    if (!d || WaitForSingleObject(d->process, 0) != WAIT_OBJECT_0)
        return;
    DWORD code = 0;
    GetExitCodeProcess(d->process, &code);
    // Deleting the session drains the pipe, which queues the last chunks. Report
    // the exit after them, unless a new session was started in between.
    delete d;
    d = nullptr;
    const int pid = m_childPid;
    QMetaObject::invokeMethod(this, [this, pid, code]() {
        if (m_childPid != pid)
            return;
        m_childPid = -1;
        emit processExited(int(code));
    }, Qt::QueuedConnection);
}
