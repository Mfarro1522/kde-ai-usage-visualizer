#include "trayicon.h"

#include "autostart.h"
#include "theme.h"

#include <QAction>
#include <QApplication>
#include <QImageReader>
#include <QMenu>
#include <QPainter>
#include <QPainterPath>
#include <QTimer>

namespace {

/// Sizes Windows asks for between 100 % and 300 % scaling.
constexpr int kIconSizes[] = {16, 20, 24, 28, 32, 40, 48};

QImage loadLogo(const QString &path, int size) {
    if (path.isEmpty() || size <= 0)
        return {};
    QImageReader reader(path);
    const QSize natural = reader.size();
    if (reader.supportsOption(QImageIOHandler::ScaledSize) && path.endsWith(QLatin1String(".svg"))) {
        reader.setScaledSize(natural.isValid()
                             ? natural.scaled(size, size, Qt::KeepAspectRatio) : QSize(size, size));
        return reader.read();
    }
    return reader.read().scaled(size, size, Qt::KeepAspectRatio, Qt::SmoothTransformation);
}

void drawLogo(QPainter &p, const QString &path, const QRectF &box) {
    const QImage logo = loadLogo(path, qRound(box.width()));
    if (logo.isNull())
        return;
    p.drawImage(QPointF(box.center().x() - logo.width() / 2.0,
                        box.center().y() - logo.height() / 2.0), logo);
}

void drawNumber(QPainter &p, const QString &text, const QRectF &box, const QColor &color) {
    QFont font(QStringLiteral("Segoe UI"));
    font.setWeight(QFont::Bold);
    font.setPixelSize(100);
    // Fit the actual glyph outline: at 16 px every pixel counts, and font
    // metrics would reserve space for ascenders and descenders digits lack.
    QPainterPath path;
    path.addText(0, 0, font, text);
    const QRectF bounds = path.boundingRect();
    const qreal scale = qMin(box.width() / bounds.width(), box.height() / bounds.height());
    p.save();
    p.translate(box.center());
    p.scale(scale, scale);
    p.translate(-bounds.center());
    p.fillPath(path, color);
    p.restore();
}

} // namespace

TrayIcon::TrayIcon(QObject *parent)
    : QObject(parent), m_taskbarIsLight(Theme::taskbarIsLight())
{
    // Several properties change together on each refresh; paint once.
    m_repaintTimer = new QTimer(this);
    m_repaintTimer->setSingleShot(true);
    m_repaintTimer->setInterval(0);
    connect(m_repaintTimer, &QTimer::timeout, this, &TrayIcon::repaint);
    connect(this, &TrayIcon::appearanceChanged, m_repaintTimer, qOverload<>(&QTimer::start));

    // Windows posts no Qt-visible event when only the taskbar mode changes.
    auto *themePoll = new QTimer(this);
    themePoll->setTimerType(Qt::VeryCoarseTimer);
    connect(themePoll, &QTimer::timeout, this, &TrayIcon::updateTaskbarTheme);
    themePoll->start(5000);

    connect(&m_icon, &QSystemTrayIcon::activated, this,
            [this](QSystemTrayIcon::ActivationReason reason) {
        if (reason == QSystemTrayIcon::Trigger)
            emit toggleRequested();
        else if (reason == QSystemTrayIcon::MiddleClick)
            emit refreshRequested();
    });
    repaint();
}

TrayIcon::~TrayIcon() {
    delete m_menu;
}

void TrayIcon::setToolTip(const QString &text) {
    // NOTIFYICONDATA.szTip holds 128 characters including the terminator.
    const QString clipped = text.size() > 127 ? text.left(126) + QChar(0x2026) : text;
    if (clipped == m_icon.toolTip())
        return;
    m_icon.setToolTip(clipped);
    emit toolTipChanged();
}

void TrayIcon::installMenu() {
    // No parent: QMenu is a QWidget and we are not.
    m_menu = new QMenu;
    connect(m_menu->addAction(tr("Open")), &QAction::triggered, this, &TrayIcon::toggleRequested);
    connect(m_menu->addAction(tr("Refresh now")), &QAction::triggered,
            this, &TrayIcon::refreshRequested);
    connect(m_menu->addAction(tr("Configure…")), &QAction::triggered,
            this, &TrayIcon::configureRequested);
    m_menu->addSeparator();
    QAction *autostart = m_menu->addAction(tr("Start with Windows"));
    autostart->setCheckable(true);
    connect(autostart, &QAction::triggered, this, [](bool on) { Autostart::setEnabled(on); });
    connect(m_menu, &QMenu::aboutToShow, autostart,
            [autostart]() { autostart->setChecked(Autostart::isEnabled()); });
    m_menu->addSeparator();
    connect(m_menu->addAction(tr("Quit")), &QAction::triggered, qApp, &QApplication::quit);
    m_icon.setContextMenu(m_menu);
}

void TrayIcon::show() {
    m_icon.show();
}

void TrayIcon::updateTaskbarTheme() {
    const bool light = Theme::taskbarIsLight();
    if (light == m_taskbarIsLight)
        return;
    m_taskbarIsLight = light;
    emit taskbarThemeChanged();
    emit appearanceChanged();
}

void TrayIcon::repaint() {
    const Look look{m_percent, m_accent, m_meterStyle, m_health, m_logoPath, m_showLogo,
                    m_taskbarIsLight};
    QIcon icon;
    for (const int size : kIconSizes)
        icon.addPixmap(QPixmap::fromImage(render(look, size)));
    m_icon.setIcon(icon);
}

QImage TrayIcon::render(const Look &look, int size) {
    QImage image(size, size, QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    QPainter p(&image);
    p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);

    const qreal s = size;
    const QColor ink = look.lightTaskbar ? QColor(0x23, 0x26, 0x29) : QColor(0xfc, 0xfc, 0xfc);
    QColor track = ink;
    track.setAlphaF(0.25f);
    const bool hasData = look.percent >= 0;
    const qreal fraction = qBound(0, look.percent, 100) / 100.0;
    const QString number = hasData ? QString::number(look.percent) : QStringLiteral("–");
    const bool logo = look.showLogo && !look.logoPath.isEmpty();

    if (look.meterStyle == QLatin1String("circle")) {
        const qreal pen = qMax(2.0, s * 0.14);
        const QRectF ring(pen / 2, pen / 2, s - pen, s - pen);
        p.setPen(QPen(track, pen));
        p.drawEllipse(ring);
        if (hasData && fraction > 0) {
            p.setPen(QPen(look.accent, pen, Qt::SolidLine, Qt::FlatCap));
            p.drawArc(ring, 90 * 16, -qRound(360 * 16 * fraction));
        }
        const qreal inner = s - 2 * pen;
        const QRectF box(pen, pen, inner, inner);
        if (logo)
            drawLogo(p, look.logoPath, box.adjusted(inner * 0.1, inner * 0.1,
                                                    -inner * 0.1, -inner * 0.1));
        else
            drawNumber(p, number, box.adjusted(inner * 0.12, inner * 0.2,
                                               -inner * 0.12, -inner * 0.2), ink);
    } else if (look.meterStyle == QLatin1String("minimal")
               || look.meterStyle == QLatin1String("text")) {
        drawNumber(p, number, QRectF(0, s * 0.1, s, s * 0.8), ink);
    } else {
        // Bar; the ASCII styles have no room here and use it as well.
        const qreal bar = qMax(3.0, qRound(s * 0.19) * 1.0);
        const qreal gap = qMax(1.0, qRound(s * 0.06) * 1.0);
        const qreal top = s - bar - gap;
        if (logo)
            drawLogo(p, look.logoPath, QRectF((s - top) / 2, 0, top, top));
        else
            drawNumber(p, number, QRectF(0, 0, s, top), ink);
        p.setPen(Qt::NoPen);
        p.setBrush(track);
        p.drawRoundedRect(QRectF(0, s - bar, s, bar), bar / 2, bar / 2);
        if (hasData && fraction > 0) {
            p.setBrush(look.accent);
            p.drawRoundedRect(QRectF(0, s - bar, qMax(bar, s * fraction), bar), bar / 2, bar / 2);
        }
    }

    // Same badge rules as PanelQuotaIndicator.qml.
    if (look.health != QLatin1String("active") && look.health != QLatin1String("loading")) {
        const QColor badge = look.health == QLatin1String("error") ? QColor(0xda, 0x44, 0x53)
                           : look.health == QLatin1String("stale") ? QColor(0xf6, 0x74, 0x00)
                                                                   : QColor(0x7f, 0x8c, 0x8d);
        const qreal d = qMax(5.0, s * 0.32);
        const QRectF dot(s - d, 0, d, d);
        p.setCompositionMode(QPainter::CompositionMode_Clear);
        p.setPen(Qt::NoPen);
        p.setBrush(Qt::black);
        p.drawEllipse(dot.adjusted(-1, -1, 1, 1));
        p.setCompositionMode(QPainter::CompositionMode_SourceOver);
        p.setBrush(badge);
        p.drawEllipse(dot);
    }
    return image;
}
