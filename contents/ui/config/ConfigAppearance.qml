import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: page
    implicitHeight: col.implicitHeight

    // Compact
    property string cfg_compact_style
    property bool cfg_compact_show_icon
    property bool cfg_compact_show_percent
    property bool cfg_compact_show_name
    property int cfg_compact_width
    property int cfg_compact_bar_height
    property int cfg_compact_circle_size

    // Expanded
    property string cfg_expanded_style
    property string cfg_expanded_meter
    property bool cfg_expanded_show_resets
    property bool cfg_expanded_show_header
    property bool cfg_expanded_show_footer
    property int cfg_expanded_width
    property bool cfg_expanded_dense

    // Shared
    property bool cfg_use_brand_colors
    property bool cfg_show_border
    property int cfg_card_radius
    property int cfg_ascii_width

    function indexOfValue(model, value) {
        for (let i = 0; i < model.length; ++i)
            if (model[i].value === value) return i
        return 0
    }

    // When style changes, pick a sensible default size (user can still drag sliders after).
    function applyCompactStyleDefaults(style) {
        const s = (style || "bar").toLowerCase()
        if (s === "circle") {
            cfg_compact_width = 72
            if (!cfg_compact_circle_size || cfg_compact_circle_size < 16)
                cfg_compact_circle_size = 18
            cfg_compact_show_percent = true
        } else if (s === "text") {
            cfg_compact_width = 90
            cfg_compact_show_percent = false
        } else if (s === "minimal") {
            cfg_compact_width = 56
            cfg_compact_show_percent = false
        } else if (s === "blocks" || s === "ascii" || s === "hash" || s === "dots" || s === "braille") {
            cfg_compact_width = 130
            if (!cfg_ascii_width) cfg_ascii_width = 8
        } else {
            // bar
            if (!cfg_compact_width || cfg_compact_width < 80)
                cfg_compact_width = 120
        }
    }

    function applyExpandedStyleDefaults(style) {
        const s = (style || "cards").toLowerCase()
        if (s === "ascii") {
            cfg_expanded_width = 300
            cfg_expanded_dense = true
        } else if (s === "circles") {
            cfg_expanded_width = 340
        } else if (s === "list" || s === "dense") {
            cfg_expanded_width = 340
            cfg_expanded_dense = true
        } else {
            if (!cfg_expanded_width || cfg_expanded_width < 300)
                cfg_expanded_width = 380
        }
    }

    readonly property var styleModel: [
        { text: i18n("Capsule bar"), value: "bar" },
        { text: i18n("Circle / ring"), value: "circle" },
        { text: i18n("Text only"), value: "text" },
        { text: i18n("Minimal number"), value: "minimal" },
        { text: i18n("ASCII blocks  █░"), value: "blocks" },
        { text: i18n("ASCII hash  #--"), value: "hash" },
        { text: i18n("ASCII dots  ●○"), value: "dots" },
        { text: i18n("Braille  ⣿⣀"), value: "braille" }
    ]

    readonly property var expandedLayoutModel: [
        { text: i18n("Cards (default)"), value: "cards" },
        { text: i18n("Dense cards"), value: "dense" },
        { text: i18n("Compact list"), value: "list" },
        { text: i18n("Circle grid"), value: "circles" },
        { text: i18n("ASCII dashboard"), value: "ascii" }
    ]

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 14

        Kirigami.Heading {
            text: i18n("Panel widget")
            level: 3
        }

        Label { text: i18n("Meter style"); opacity: 0.7 }
        ComboBox {
            Layout.fillWidth: true
            model: page.styleModel
            textRole: "text"
            valueRole: "value"
            Component.onCompleted: currentIndex = page.indexOfValue(model, cfg_compact_style || "bar")
            onActivated: {
                cfg_compact_style = currentValue
                page.applyCompactStyleDefaults(currentValue)
            }
        }

        CheckBox {
            text: i18n("Show brand icon")
            checked: cfg_compact_show_icon
            onToggled: cfg_compact_show_icon = checked
        }
        CheckBox {
            text: i18n("Show percent")
            checked: cfg_compact_show_percent
            onToggled: cfg_compact_show_percent = checked
        }
        CheckBox {
            text: i18n("Show provider name")
            checked: cfg_compact_show_name
            onToggled: cfg_compact_show_name = checked
        }

        Label {
            text: i18n("Widget width: %1 px (bar style / manual)", cfg_compact_width)
            opacity: 0.7
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        Slider {
            Layout.fillWidth: true
            from: 48; to: 280; stepSize: 4
            value: cfg_compact_width
            onMoved: cfg_compact_width = Math.round(value)
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.55
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            text: i18n("Circle / text / ASCII auto-fit the panel. Changing meter style resets a sensible width; drag the slider to override.")
        }

        Label { text: i18n("Bar thickness: %1 px", cfg_compact_bar_height); opacity: 0.7 }
        Slider {
            Layout.fillWidth: true
            from: 3; to: 14; stepSize: 1
            value: cfg_compact_bar_height
            onMoved: cfg_compact_bar_height = Math.round(value)
        }

        Label { text: i18n("Circle size: %1 px", cfg_compact_circle_size); opacity: 0.7 }
        Slider {
            Layout.fillWidth: true
            from: 12; to: 36; stepSize: 1
            value: cfg_compact_circle_size
            onMoved: cfg_compact_circle_size = Math.round(value)
        }

        Kirigami.Separator { Layout.fillWidth: true }

        Kirigami.Heading {
            text: i18n("Popup (on click)")
            level: 3
        }

        Label { text: i18n("Layout"); opacity: 0.7 }
        ComboBox {
            Layout.fillWidth: true
            model: page.expandedLayoutModel
            textRole: "text"
            valueRole: "value"
            Component.onCompleted: currentIndex = page.indexOfValue(model, cfg_expanded_style || "cards")
            onActivated: {
                cfg_expanded_style = currentValue
                page.applyExpandedStyleDefaults(currentValue)
            }
        }

        Label { text: i18n("Meter inside cards"); opacity: 0.7 }
        ComboBox {
            Layout.fillWidth: true
            model: page.styleModel
            textRole: "text"
            valueRole: "value"
            Component.onCompleted: currentIndex = page.indexOfValue(model, cfg_expanded_meter || "bar")
            onActivated: cfg_expanded_meter = currentValue
        }

        CheckBox {
            text: i18n("Show reset countdowns")
            checked: cfg_expanded_show_resets
            onToggled: cfg_expanded_show_resets = checked
        }
        CheckBox {
            text: i18n("Show header title")
            checked: cfg_expanded_show_header
            onToggled: cfg_expanded_show_header = checked
        }
        CheckBox {
            text: i18n("Show footer buttons")
            checked: cfg_expanded_show_footer
            onToggled: cfg_expanded_show_footer = checked
        }
        CheckBox {
            text: i18n("Dense spacing")
            checked: cfg_expanded_dense
            onToggled: cfg_expanded_dense = checked
        }

        Label { text: i18n("Popup width: %1 px", cfg_expanded_width); opacity: 0.7 }
        Slider {
            Layout.fillWidth: true
            from: 240; to: 560; stepSize: 10
            value: cfg_expanded_width
            onMoved: cfg_expanded_width = Math.round(value)
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.55
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            text: i18n("Popup height always hugs content (no empty gap). Width auto-adjusts when you change layout; slider overrides after.")
        }

        Kirigami.Separator { Layout.fillWidth: true }

        Kirigami.Heading {
            text: i18n("Look & feel")
            level: 3
        }

        CheckBox {
            text: i18n("Use brand colors per provider")
            checked: cfg_use_brand_colors
            onToggled: cfg_use_brand_colors = checked
        }
        CheckBox {
            text: i18n("Show borders")
            checked: cfg_show_border
            onToggled: cfg_show_border = checked
        }

        Label { text: i18n("Corner radius: %1", cfg_card_radius); opacity: 0.7 }
        Slider {
            Layout.fillWidth: true
            from: 0; to: 20; stepSize: 1
            value: cfg_card_radius
            onMoved: cfg_card_radius = Math.round(value)
        }

        Label { text: i18n("ASCII meter width: %1 cells", cfg_ascii_width); opacity: 0.7 }
        Slider {
            Layout.fillWidth: true
            from: 6; to: 24; stepSize: 1
            value: cfg_ascii_width
            onMoved: cfg_ascii_width = Math.round(value)
        }

        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            text: i18n("Tip: middle-click the panel widget to refresh. Changes apply after closing Settings.")
        }
    }
}
