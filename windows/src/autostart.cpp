#include "autostart.h"

#include <QCoreApplication>
#include <QDir>
#include <QSettings>

namespace {
const QString kRunKey = QStringLiteral(
    "HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run");
// Also removed by windows/scripts/uninstall.ps1.
const QString kValueName = QStringLiteral("KDE AI Usage Visualizer");

QString command() {
    return QLatin1Char('"') + QDir::toNativeSeparators(QCoreApplication::applicationFilePath())
         + QLatin1Char('"');
}
} // namespace

namespace Autostart {

bool isEnabled() {
    return QSettings(kRunKey, QSettings::NativeFormat).value(kValueName).toString()
               .compare(command(), Qt::CaseInsensitive) == 0;
}

void setEnabled(bool on) {
    QSettings run(kRunKey, QSettings::NativeFormat);
    if (on)
        run.setValue(kValueName, command());
    else
        run.remove(kValueName);
}

} // namespace Autostart
