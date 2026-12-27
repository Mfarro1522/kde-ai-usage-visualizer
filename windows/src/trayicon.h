#pragma once

#include <QColor>
#include <QObject>
#include <QRect>
#include <QSystemTrayIcon>

QT_BEGIN_NAMESPACE
class QAction;
class QMenu;
class QTimer;
QT_END_NAMESPACE

/// Notification-area icon: the Windows counterpart of PanelQuotaIndicator.qml.
///
/// A pure presenter. windows/qml/Main.qml binds the properties from the same
/// UsageUiModel.js helpers the Plasma panel uses; this class only paints them.
class TrayIcon : public QObject {
    Q_OBJECT
    /// Remaining quota 0..100, or -1 when there is no data.
    Q_PROPERTY(int percent MEMBER m_percent NOTIFY appearanceChanged)
    Q_PROPERTY(QColor accent MEMBER m_accent NOTIFY appearanceChanged)
    /// compact_style from the shared configuration (bar | circle | minimal | …).
    Q_PROPERTY(QString meterStyle MEMBER m_meterStyle NOTIFY appearanceChanged)
    /// Result of UsageUiModel.providerHealth().
    Q_PROPERTY(QString health MEMBER m_health NOTIFY appearanceChanged)
    Q_PROPERTY(QString logoPath MEMBER m_logoPath NOTIFY appearanceChanged)
    Q_PROPERTY(bool showLogo MEMBER m_showLogo NOTIFY appearanceChanged)
    Q_PROPERTY(QString toolTip READ toolTip WRITE setToolTip NOTIFY toolTipChanged)
    Q_PROPERTY(bool taskbarIsLight READ taskbarIsLight NOTIFY taskbarThemeChanged)
public:
    struct Look {
        int percent = -1;
        QColor accent;
        QString meterStyle;
        QString health;
        QString logoPath;
        bool showLogo = true;
        bool lightTaskbar = false;
    };

    explicit TrayIcon(QObject *parent = nullptr);
    ~TrayIcon() override;

    QString toolTip() const { return m_icon.toolTip(); }
    void setToolTip(const QString &text);
    bool taskbarIsLight() const { return m_taskbarIsLight; }
    QRect geometry() const { return m_icon.geometry(); }

    /// Build the context menu. Separate from the constructor because it needs
    /// the translations.
    void installMenu();
    void show();

    /// Paint the icon at `size` physical pixels. Static so tests can render it.
    static QImage render(const Look &look, int size);

signals:
    void appearanceChanged();
    void toolTipChanged();
    void taskbarThemeChanged();
    void toggleRequested();
    void refreshRequested();
    void configureRequested();

private:
    void repaint();
    void updateTaskbarTheme();

    QSystemTrayIcon m_icon;
    QMenu *m_menu = nullptr;
    QTimer *m_repaintTimer = nullptr;

    int m_percent = -1;
    QColor m_accent = QColor(0x3d, 0xae, 0xe9);
    QString m_meterStyle = QStringLiteral("bar");
    QString m_health = QStringLiteral("empty");
    QString m_logoPath;
    bool m_showLogo = true;
    bool m_taskbarIsLight = false;
};
