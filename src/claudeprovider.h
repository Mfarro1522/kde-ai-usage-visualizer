#pragma once

#include "provider.h"
#include "ptysession.h"
#include <QTimer>
#include <QString>

/// Anthropic Claude Code — PTY probe of `claude` /status (reuses local CLI session).
class ClaudeProvider : public Provider {
    Q_OBJECT
public:
    explicit ClaudeProvider(QObject *parent = nullptr);
    ~ClaudeProvider() override;

    void refresh() override;
    void recheckAvailability() override;
    void forceAbort() override;
    QString authHint() const override { return QStringLiteral("Uses local Claude Code CLI session"); }

private slots:
    void onPtyData(const QByteArray &data);
    void onProcessExited(int code);
    void sendStatus();

private:
    void cleanup();
    void parseOutput(const QString &output);
    void fail(const QString &msg);

    PtySession *m_session = nullptr;
    QTimer m_debounce;
    QTimer m_timeout;
    QString m_buffer;
    bool m_fetching = false;
    bool m_statusSent = false;
    int m_arrowsSent = 0;
    int m_parseAttempts = 0;
};
