#pragma once

#include <QObject>
#include <QPoint>

QT_BEGIN_NAMESPACE
class QQuickWindow;
QT_END_NAMESPACE
class TrayIcon;

/// Window integration that Plasma gives applets for free: placing the popup
/// next to the icon, and native window decoration.
class Shell : public QObject {
    Q_OBJECT
public:
    explicit Shell(const TrayIcon *tray, QObject *parent = nullptr)
        : QObject(parent), m_tray(tray) {}

    /// Top-left corner for a popup of this size: next to the tray icon, on the
    /// inner side of the taskbar, whichever screen edge that is on.
    Q_INVOKABLE QPoint popupPosition(int width, int height) const;

    /// Rounded corners and shadow for the frameless popup (Windows 11), and a
    /// title bar that matches the current light / dark mode.
    Q_INVOKABLE void decorate(QQuickWindow *window, bool dark, bool popup) const;

private:
    const TrayIcon *m_tray;
};
