#pragma once

#include "provider.h"
#include <QProcess>
#include <QByteArray>
#include <QJsonObject>
#include <QTimer>

/// OpenAI Codex — JSON-RPC via `codex app-server` (reuses ~/.codex/auth.json).
class CodexProvider : public Provider {
    Q_OBJECT
public:
    explicit CodexProvider(QObject *parent = nullptr);
    ~CodexProvider() override;

    void refresh() override;
    void recheckAvailability() override;
    void forceAbort() override;
    QString authHint() const override { return QStringLiteral("Uses local Codex CLI session (~/.codex)"); }

private slots:
    void onStarted();
    void onReadyRead();
    void onFinished(int code, QProcess::ExitStatus st);
    void onError(QProcess::ProcessError err);
    void onTimeout();

private:
    enum class Phase { Idle, Init, Fetching, Done };

    void sendJson(const QJsonObject &obj);
    void handleLine(const QByteArray &line);
    void finishOk();
    void fail(const QString &msg);
    void stopProcess();
    void discardProcess();
    void recoverStalledProcess(const QString &reason);

    QProcess *m_proc = nullptr;
    QByteArray m_buf;
    QTimer m_timeout;
    QDateTime m_startedAt;
    QDateTime m_doneAt;
    Phase m_phase = Phase::Idle;
    int m_nextId = 1;
    int m_initId = -1;
    int m_limitsId = -1;
};
