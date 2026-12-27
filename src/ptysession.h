#pragma once

#include <QObject>
#include <QByteArray>
#include <QString>
#include <QStringList>

struct PtySessionPrivate; // Windows only

/// Minimal PTY session for CLI TUI tools like `claude`.
///
/// Implemented once per OS: src/platform/linux/ptysession.cpp (openpty/fork) and
/// src/platform/windows/ptysession.cpp (ConPTY).
class PtySession : public QObject {
    Q_OBJECT
public:
    explicit PtySession(QObject *parent = nullptr);
    ~PtySession() override;
    PtySession(const PtySession &) = delete;
    PtySession &operator=(const PtySession &) = delete;

    bool start(const QString &program, const QStringList &args = {});
    void write(const QByteArray &data);
    void close();
    bool isRunning() const;
    /// PID of the spawned child, or -1 when none is running. Exposed for tests.
    int childPid() const { return m_childPid; }

signals:
    void dataRead(const QByteArray &data);
    void processExited(int exitCode);

private:
    void onReadyRead();
    void onChildExited();

    int m_childPid = -1;
    // Linux backend
    int m_masterFd = -1;
    class QSocketNotifier *m_readNotifier = nullptr;
    // Windows backend
    PtySessionPrivate *d = nullptr;
};
