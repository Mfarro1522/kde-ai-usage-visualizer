// Windows stand-in for Kirigami.Icon.
//
// `source` is either a file path / URL (provider logos) or a freedesktop icon
// name, looked up in windows/icons/aiusage. A name without an SVG there draws
// nothing, and tests/test_shim.cpp fails.

import QtQuick
import QtQuick.Controls.impl as Impl

Item {
    id: root

    property string source: ""
    property bool isMask: !_isFile
    property color color: Theme.textColor

    readonly property bool _isFile: source.indexOf("/") >= 0 || source.indexOf(":") >= 0

    implicitWidth: Units.iconSizes.smallMedium
    implicitHeight: Units.iconSizes.smallMedium

    function _toUrl(path) {
        if (/^(file|qrc|https?):/.test(path))
            return path
        return (path.charAt(0) === "/" ? "file://" : "file:///")
            + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F")
    }

    Impl.IconImage {
        anchors.fill: parent
        name: root._isFile ? "" : root.source
        source: root._isFile ? root._toUrl(root.source) : ""
        sourceSize: Qt.size(Math.max(1, root.width), Math.max(1, root.height))
        color: root.isMask ? root.color : "transparent"
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
}
