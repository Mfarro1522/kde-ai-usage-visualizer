#include "theme.h"

#include <QApplication>
#include <QFont>
#include <QIcon>
#include <QPalette>
#include <QSettings>
#include <QStyleHints>

namespace {

struct BreezeColors {
    QColor window, base, alternate, button, text, inactive, highlight, highlightedText, tooltip;
};

const BreezeColors kLight{"#eff0f1", "#ffffff", "#f7f7f7", "#fcfcfc", "#232629",
                          "#707d8a", "#3daee9", "#ffffff", "#f7f7f7"};
const BreezeColors kDark{"#202326", "#141618", "#1d1f22", "#292c30", "#fcfcfc",
                         "#a1a9b1", "#3daee9", "#fcfcfc", "#292c30"};

void applyPalette() {
    const bool dark = QGuiApplication::styleHints()->colorScheme() == Qt::ColorScheme::Dark;
    const BreezeColors &c = dark ? kDark : kLight;

    QPalette p(c.button, c.window);
    for (const auto group : {QPalette::Active, QPalette::Inactive, QPalette::Disabled}) {
        const QColor text = group == QPalette::Disabled ? c.inactive : c.text;
        p.setColor(group, QPalette::Window, c.window);
        p.setColor(group, QPalette::WindowText, text);
        p.setColor(group, QPalette::Base, c.base);
        p.setColor(group, QPalette::AlternateBase, c.alternate);
        p.setColor(group, QPalette::Text, text);
        p.setColor(group, QPalette::Button, c.button);
        p.setColor(group, QPalette::ButtonText, text);
        p.setColor(group, QPalette::BrightText, c.highlightedText);
        p.setColor(group, QPalette::PlaceholderText, c.inactive);
        p.setColor(group, QPalette::Highlight, c.highlight);
        p.setColor(group, QPalette::HighlightedText, c.highlightedText);
        p.setColor(group, QPalette::Accent, c.highlight);
        p.setColor(group, QPalette::Link, c.highlight);
        p.setColor(group, QPalette::ToolTipBase, c.tooltip);
        p.setColor(group, QPalette::ToolTipText, c.text);
    }
    QApplication::setPalette(p);
}

} // namespace

namespace Theme {

void install() {
    QIcon::setThemeSearchPaths({QStringLiteral(":/windows/icons")});
    QIcon::setThemeName(QStringLiteral("aiusage"));

    QFont font(QStringLiteral("Segoe UI"));
    font.setPixelSize(13);
    QApplication::setFont(font);

    applyPalette();
    QObject::connect(QGuiApplication::styleHints(), &QStyleHints::colorSchemeChanged,
                     qApp, &applyPalette);
}

bool taskbarIsLight() {
    const QSettings s(QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\"
                                     "CurrentVersion\\Themes\\Personalize"),
                      QSettings::NativeFormat);
    return s.value(QStringLiteral("SystemUsesLightTheme"), 0).toInt() != 0;
}

} // namespace Theme
