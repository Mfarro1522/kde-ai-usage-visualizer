import QtQuick
import QtQuick.Controls as QQC2

QQC2.Label {
    property int level: 1

    font.pixelSize: Math.round(Theme.defaultFont.pixelSize
                               * (level <= 1 ? 1.35 : level === 2 ? 1.2 : level === 3 ? 1.15 : 1.1))
    font.weight: Font.DemiBold
    color: Theme.textColor
    Accessible.role: Accessible.Heading
}
