#include "shell.h"
#include "trayicon.h"

#include <QCursor>
#include <QGuiApplication>
#include <QQuickWindow>
#include <QScreen>

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <dwmapi.h>

QPoint Shell::popupPosition(int width, int height) const {
    constexpr int kMargin = 8;
    QRect icon = m_tray->geometry();
    if (!icon.isValid())
        icon = QRect(QCursor::pos(), QSize(1, 1));
    const QPoint anchor = icon.center();
    const QScreen *screen = QGuiApplication::screenAt(anchor);
    if (!screen)
        screen = QGuiApplication::primaryScreen();
    const QRect full = screen->geometry();
    const QRect area = screen->availableGeometry();

    int x = anchor.x() - width / 2;
    int y = anchor.y() - height / 2;
    if (area.top() > full.top())
        y = area.top() + kMargin;
    else if (area.left() > full.left())
        x = area.left() + kMargin;
    else if (area.right() < full.right())
        x = area.right() - width - kMargin;
    else if (area.bottom() < full.bottom() || anchor.y() > full.center().y())
        y = area.bottom() - height - kMargin;
    else
        y = area.top() + kMargin; // auto-hidden taskbar at the top

    x = qBound(area.left() + kMargin, x, qMax(area.left() + kMargin, area.right() - width - kMargin));
    y = qBound(area.top() + kMargin, y, qMax(area.top() + kMargin, area.bottom() - height - kMargin));
    return {x, y};
}

void Shell::decorate(QQuickWindow *window, bool dark, bool popup) const {
    if (!window)
        return;
    // Attribute numbers from dwmapi.h of the Windows 11 SDK. Windows 10 rejects
    // the ones it does not know, which only costs the decoration.
    constexpr DWORD kUseImmersiveDarkMode = 20;
    constexpr DWORD kWindowCornerPreference = 33;
    constexpr DWORD kBorderColor = 34;
    const auto hwnd = reinterpret_cast<HWND>(window->winId());
    const BOOL darkMode = dark;
    DwmSetWindowAttribute(hwnd, kUseImmersiveDarkMode, &darkMode, sizeof(darkMode));
    if (popup) {
        const DWORD round = 2; // DWMWCP_ROUND
        DwmSetWindowAttribute(hwnd, kWindowCornerPreference, &round, sizeof(round));
        const COLORREF border = dark ? RGB(0x4c, 0x50, 0x54) : RGB(0xbc, 0xc0, 0xc4);
        DwmSetWindowAttribute(hwnd, kBorderColor, &border, sizeof(border));
    }
}
