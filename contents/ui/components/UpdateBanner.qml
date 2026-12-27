// UpdateBanner — "a new version is available", with the button that installs it.
// Hidden unless there is something to install. Shared by both hosts.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import io.github.mfarro1522.aiusage
import ".."

Rectangle {
    id: root

    readonly property bool installing: UpdateManager.state === UpdateManager.Installing
    readonly property bool failed: UpdateManager.state === UpdateManager.InstallFailed

    visible: UpdateManager.available
    implicitHeight: row.implicitHeight + uiTokens.spacingSm * 2
    radius: uiTokens.radiusSm
    color: uiTokens.brandWash(uiTokens.highlightColor, 0.14)
    border.width: 1
    border.color: uiTokens.brandWash(uiTokens.highlightColor, 0.35)

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.leftMargin: uiTokens.padSm
        anchors.rightMargin: uiTokens.spacingSm
        spacing: uiTokens.spacingSm

        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: root.installing ? i18n("Updating… it will restart by itself")
                : root.failed ? i18n("The update failed")
                : i18n("Version %1 is available", UpdateManager.latestVersion)
            color: uiTokens.textColor
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            wrapMode: Text.WordWrap
        }
        QQC2.BusyIndicator {
            visible: root.installing
            running: visible
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20
        }
        PlasmaComponents.Button {
            visible: !root.installing
            text: !UpdateManager.canInstall ? i18n("View")
                : root.failed ? i18n("Retry") : i18n("Update")
            onClicked: UpdateManager.canInstall ? UpdateManager.install()
                                                : Qt.openUrlExternally(UpdateManager.releasesUrl)
        }
    }

    UiTokens { id: uiTokens }
}
