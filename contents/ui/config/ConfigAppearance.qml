import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../colorThemes.js" as Themes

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
    property string cfg_color_mode
    property string cfg_palette_family
    property int cfg_palette_variant

    function indexOfValue(model, value) {
        for (let i = 0; i < model.length; ++i)
            if (model[i].value === value) return i
        return 0
    }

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
        } else if (!cfg_compact_width || cfg_compact_width < 80) {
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
        } else if (!cfg_expanded_width || cfg_expanded_width < 300) {
            cfg_expanded_width = 380
        }
    }

    function resetToDefaults() {
        const d = Themes.appearanceDefaults()
        cfg_compact_style = d.compact_style
        cfg_compact_show_icon = d.compact_show_icon
        cfg_compact_show_percent = d.compact_show_percent
        cfg_compact_show_name = d.compact_show_name
        cfg_compact_width = d.compact_width
        cfg_compact_bar_height = d.compact_bar_height
        cfg_compact_circle_size = d.compact_circle_size
        cfg_expanded_style = d.expanded_style
        cfg_expanded_meter = d.expanded_meter
        cfg_expanded_show_resets = d.expanded_show_resets
        cfg_expanded_show_header = d.expanded_show_header
        cfg_expanded_show_footer = d.expanded_show_footer
        cfg_expanded_width = d.expanded_width
        cfg_expanded_dense = d.expanded_dense
        cfg_use_brand_colors = d.use_brand_colors
        cfg_show_border = d.show_border
        cfg_card_radius = d.card_radius
        cfg_ascii_width = d.ascii_width
        cfg_color_mode = d.color_mode
        cfg_palette_family = d.palette_family
        cfg_palette_variant = d.palette_variant

        // refresh combo indices
        compactStyleBox.currentIndex = page.indexOfValue(page.styleModel, cfg_compact_style)
        expandedStyleBox.currentIndex = page.indexOfValue(page.expandedLayoutModel, cfg_expanded_style)
        meterBox.currentIndex = page.indexOfValue(page.styleModel, cfg_expanded_meter)
        colorModeBox.currentIndex = page.indexOfValue(page.colorModeModel, cfg_color_mode)
        familyBox.currentIndex = Math.max(0, Themes.familyList().indexOf(cfg_palette_family))
        variantBox.model = page.variantModel
        variantBox.currentIndex = Math.min(cfg_palette_variant, Math.max(0, variantBox.count - 1))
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

    readonly property var colorModeModel: [
        { text: i18n("Brand colors (per provider)"), value: "brand" },
        { text: i18n("Color palette"), value: "palette" },
        { text: i18n("System theme highlight"), value: "theme" }
    ]

    readonly property var familyModel: {
        const labels = {
            pastel: i18n("Pastel"),
            neon: i18n("Neon"),
            earth: i18n("Earth"),
            ocean: i18n("Ocean"),
            sunset: i18n("Sunset"),
            mono: i18n("Mono"),
            vibrant: i18n("Vibrant")
        }
        return Themes.familyList().map(f => ({ text: labels[f] || f, value: f }))
    }

    readonly property var variantModel: {
        const fam = cfg_palette_family || "pastel"
        return Themes.variants(fam).map((v, i) => ({ text: v.name, value: i }))
    }

    readonly property var previewColors: Themes.colors(cfg_palette_family || "pastel", cfg_palette_variant || 0)

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 14

        // ── Reset ───────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Kirigami.Heading {
                text: i18n("Appearance")
                level: 2
                Layout.fillWidth: true
            }
            Button {
                text: i18n("Reset to defaults")
                icon.name: "edit-reset"
                onClicked: page.resetToDefaults()
            }
        }

        Kirigami.Heading {
            text: i18n("Panel widget")
            level: 3
        }

        Label { text: i18n("Meter style"); opacity: 0.7 }
        ComboBox {
            id: compactStyleBox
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
            id: expandedStyleBox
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
            id: meterBox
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

        Kirigami.Separator { Layout.fillWidth: true }

        // ── Colors ──────────────────────────────────────────────────
        Kirigami.Heading {
            text: i18n("Colors")
            level: 3
        }

        Label { text: i18n("Color source"); opacity: 0.7 }
        ComboBox {
            id: colorModeBox
            Layout.fillWidth: true
            model: page.colorModeModel
            textRole: "text"
            valueRole: "value"
            Component.onCompleted: currentIndex = page.indexOfValue(model, cfg_color_mode || "brand")
            onActivated: {
                cfg_color_mode = currentValue
                // keep legacy flag in sync
                cfg_use_brand_colors = (currentValue === "brand")
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: (cfg_color_mode || "brand") === "palette"
            opacity: visible ? 1 : 0

            Label { text: i18n("Palette family"); opacity: 0.7 }
            ComboBox {
                id: familyBox
                Layout.fillWidth: true
                model: page.familyModel
                textRole: "text"
                valueRole: "value"
                Component.onCompleted: currentIndex = Math.max(0, Themes.familyList().indexOf(cfg_palette_family || "pastel"))
                onActivated: {
                    cfg_palette_family = currentValue
                    cfg_palette_variant = 0
                    variantBox.model = page.variantModel
                    variantBox.currentIndex = 0
                }
            }

            Label { text: i18n("Variant"); opacity: 0.7 }
            ComboBox {
                id: variantBox
                Layout.fillWidth: true
                model: page.variantModel
                textRole: "text"
                valueRole: "value"
                Component.onCompleted: currentIndex = Math.min(cfg_palette_variant || 0, Math.max(0, count - 1))
                onActivated: cfg_palette_variant = currentValue
            }

            Label { text: i18n("Preview"); opacity: 0.7 }
            Row {
                spacing: 6
                Repeater {
                    model: page.previewColors
                    delegate: Rectangle {
                        width: 28
                        height: 28
                        radius: 6
                        color: modelData
                        border.color: Qt.rgba(1, 1, 1, 0.2)
                        border.width: 1
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: 0.55
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                text: i18n("Providers cycle through these colors in order (1st enabled → 1st swatch, etc.).")
            }
        }

        Label {
            visible: (cfg_color_mode || "brand") === "theme"
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.65
            text: i18n("Uses your Plasma/Kirigami highlight color for all meters.")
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

        Button {
            Layout.fillWidth: true
            text: i18n("Reset all appearance to defaults")
            icon.name: "edit-clear-all"
            onClicked: page.resetToDefaults()
        }

        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            text: i18n("Tip: middle-click the panel widget to refresh. Apply/OK to save.")
        }
    }
}
