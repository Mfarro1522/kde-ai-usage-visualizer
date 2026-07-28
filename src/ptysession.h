#pragma once

#include <QObject>
#include <QByteArray>
#include <QString>
#include <QStringList>

/// Minimal PTY session (Linux) for CLI TUI tools like `claude`.
class PtySession : public QObject {
    Q_OBJECT
public:
    explicit PtySession(QObject *parent = nullptr);
    ~PtySession() override;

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

    int m_masterFd = -1;
    int m_childPid = -1;
    class QSocketNotifier *m_readNotifier = nullptr;
};
