// UpdateRow — installed version and update button for the settings page.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage

RowLayout {
    id: root

    readonly property bool busy: UpdateManager.state === UpdateManager.Checking
                                 || UpdateManager.state === UpdateManager.Installing

    spacing: 8

    Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: {
            const version = i18n("Version %1", UpdateManager.currentVersion)
            switch (UpdateManager.state) {
            case UpdateManager.Checking: return version + " · " + i18n("Checking for updates…")
            case UpdateManager.CheckFailed: return version + " · " + i18n("Could not check for updates")
            case UpdateManager.Installing: return version + " · " + i18n("Updating… it will restart by itself")
            case UpdateManager.InstallFailed: return version + " · " + i18n("The update failed")
            }
            if (UpdateManager.available)
                return version + " · " + i18n("Version %1 is available", UpdateManager.latestVersion)
            return UpdateManager.latestVersion ? version + " · " + i18n("Up to date") : version
        }
    }
    Button {
        enabled: !root.busy
        icon.name: "view-refresh"
        text: !UpdateManager.available ? i18n("Check for updates")
            : UpdateManager.canInstall ? i18n("Update") : i18n("View")
        onClicked: {
            if (!UpdateManager.available)
                UpdateManager.check()
            else if (UpdateManager.canInstall)
                UpdateManager.install()
            else
                Qt.openUrlExternally(UpdateManager.releasesUrl)
        }
    }
}
