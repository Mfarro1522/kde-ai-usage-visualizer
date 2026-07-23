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
    property string cfg_color_mode
    property string cfg_palette_family
    property int cfg_palette_variant

    // Phase 7 keys (PLAN §10)
    property string cfg_ui_density
    property int cfg_appearance_preset_version

    // ── Inline palettes (no JS import — Plasma config engine is picky) ──
    readonly property var palettes: ({
        "pastel": [
            { name: "Pastel Bloom", colors: ["#F4A5AE", "#FFD6A5", "#FDFFB6", "#CAFFBF", "#9BF6FF", "#BDB2FF"] },
            { name: "Pastel Dust",  colors: ["#E8B4B8", "#E6CCB2", "#DDBEA9", "#B7B7A4", "#A5A58D", "#CB997E"] },
            { name: "Pastel Sky",   colors: ["#A2D2FF", "#BDE0FE", "#CDB4DB", "#FFC8DD", "#FFAFCC", "#B5EAD7"] },
            { name: "Pastel Mint",  colors: ["#B5EAD7", "#C7F9CC", "#E2F0CB", "#FFDAC1", "#FFB7B2", "#A0E7E5"] }
        ],
        "neon": [
            { name: "Neon Cyber",  colors: ["#FF2E63", "#08D9D6", "#EAEAEA", "#FF9A3C", "#7B2CBF", "#00F5D4"] },
            { name: "Neon Vapor",  colors: ["#FF71CE", "#01CDFE", "#05FFA1", "#B967FF", "#FFFB96", "#FF6B6B"] },
            { name: "Neon Acid",   colors: ["#39FF14", "#FF10F0", "#00F0FF", "#FFF01F", "#FF5F1F", "#BF00FF"] }
        ],
        "earth": [
            { name: "Earth Clay",   colors: ["#BC6C25", "#DDA15E", "#FEFAE0", "#606C38", "#283618", "#A3B18A"] },
            { name: "Earth Forest", colors: ["#2D6A4F", "#40916C", "#52B788", "#74C69D", "#95D5B2", "#1B4332"] },
            { name: "Earth Sand",   colors: ["#CB997E", "#DDBEA9", "#FFE8D6", "#B7B7A4", "#A5A58D", "#6B705C"] }
        ],
        "ocean": [
            { name: "Ocean Deep",  colors: ["#03045E", "#0077B6", "#00B4D8", "#90E0EF", "#CAF0F8", "#48CAE4"] },
            { name: "Ocean Coral", colors: ["#05668D", "#028090", "#00A896", "#02C39A", "#F0F3BD", "#EE6C4D"] },
            { name: "Ocean Night", colors: ["#0D1B2A", "#1B263B", "#415A77", "#778DA9", "#E0E1DD", "#4CC9F0"] }
        ],
        "sunset": [
            { name: "Sunset Glow", colors: ["#FF6B35", "#F7C59F", "#EFEFD0", "#004E89", "#1A659E", "#FF9F1C"] },
            { name: "Sunset Dusk", colors: ["#F72585", "#B5179E", "#7209B7", "#560BAD", "#480CA8", "#3A0CA3"] },
            { name: "Sunset Warm", colors: ["#FFBA08", "#FAA307", "#F48C06", "#E85D04", "#DC2F02", "#D00000"] }
        ],
        "mono": [
            { name: "Mono Cool", colors: ["#F8F9FA", "#E9ECEF", "#DEE2E6", "#ADB5BD", "#6C757D", "#343A40"] },
            { name: "Mono Warm", colors: ["#FAF3E0", "#E8D5B7", "#C7B198", "#A67C52", "#7D5A50", "#4A3728"] },
            { name: "Mono Ink",  colors: ["#E0E0E0", "#BDBDBD", "#9E9E9E", "#757575", "#616161", "#212121"] }
        ],
        "vibrant": [
            { name: "Vibrant Pop",   colors: ["#EF476F", "#FFD166", "#06D6A0", "#118AB2", "#073B4C", "#9B5DE5"] },
            { name: "Vibrant Retro", colors: ["#FF6B6B", "#4ECDC4", "#FFE66D", "#1A535C", "#F7FFF7", "#FF9F1C"] }
        ]
    })

    readonly property var familyKeys: ["pastel", "neon", "earth", "ocean", "sunset", "mono", "vibrant"]

    function indexOfValue(model, value) {
        for (let i = 0; i < model.length; ++i)
            if (model[i].value === value) return i
        return 0
    }

    function familyVariants(fam) {
        return palettes[fam] || palettes["pastel"] || []
    }

    function previewCols() {
        const fam = cfg_palette_family || "pastel"
        const list = familyVariants(fam)
        if (!list.length) return []
        const i = Math.max(0, Math.min(list.length - 1, cfg_palette_variant | 0))
        return list[i].colors
    }

    function applyCompactStyleDefaults(style) {
        const s = (style || "bar").toLowerCase()
        if (s === "circle") {
            cfg_compact_width = 72
            cfg_compact_circle_size = Math.max(cfg_compact_circle_size || 0, 18)
            cfg_compact_show_percent = true
        } else if (s === "text") {
            cfg_compact_width = 90
            cfg_compact_show_percent = false
        } else if (s === "minimal") {
            cfg_compact_width = 56
            cfg_compact_show_percent = false
        } else if (["blocks", "ascii", "hash", "dots", "braille"].indexOf(s) >= 0) {
            cfg_compact_width = 130
            if (!cfg_ascii_width) cfg_ascii_width = 8
        } else if (!cfg_compact_width || cfg_compact_width < 80) {
            cfg_compact_width = 120
        }
    }

    function applyExpandedStyleDefaults(style) {
        const s = (style || "overview").toLowerCase()
        if (s === "overview") {
            // Redesigned summary+detail layout (PLAN §7.2). Target ~400.
            if (!cfg_expanded_width || cfg_expanded_width < 340) cfg_expanded_width = 400
            cfg_expanded_dense = false
        } else if (s === "ascii") {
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
        cfg_compact_style = "bar"
        cfg_compact_show_icon = true
        cfg_compact_show_percent = true
        cfg_compact_show_name = false
        cfg_compact_width = 120
        cfg_compact_bar_height = 6
        cfg_compact_circle_size = 18
        cfg_expanded_style = "overview"
        cfg_expanded_meter = "bar"
        cfg_expanded_show_resets = true
        cfg_expanded_show_header = true
        cfg_expanded_show_footer = true
        cfg_expanded_width = 400
        cfg_expanded_dense = false
        cfg_use_brand_colors = true
        cfg_show_border = true
        cfg_card_radius = 8
        cfg_ascii_width = 10
        cfg_color_mode = "brand"
        cfg_palette_family = "pastel"
        cfg_palette_variant = 0
        cfg_ui_density = "comfortable"
        cfg_appearance_preset_version = 2

        compactStyleBox.currentIndex = page.indexOfValue(page.styleModel, "bar")
        panelShapeBox.currentIndex = page.indexOfValue(page.panelShapeModel, "bar")
        densityBox.currentIndex = page.indexOfValue(page.densityModel, "comfortable")
        expandedStyleBox.currentIndex = page.indexOfValue(page.expandedLayoutModel, "overview")
        meterBox.currentIndex = page.indexOfValue(page.styleModel, "bar")
        colorModeBox.currentIndex = 0
        familyBox.currentIndex = 0
        variantBox.currentIndex = 0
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
        { text: i18n("Summary + detail (recommended)"), value: "overview" },
        { text: i18n("Cards"), value: "cards" },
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

    readonly property var familyModel: [
        { text: i18n("Pastel"), value: "pastel" },
        { text: i18n("Neon"), value: "neon" },
        { text: i18n("Earth"), value: "earth" },
        { text: i18n("Ocean"), value: "ocean" },
        { text: i18n("Sunset"), value: "sunset" },
        { text: i18n("Mono"), value: "mono" },
        { text: i18n("Vibrant"), value: "vibrant" }
    ]

    readonly property bool paletteMode: (cfg_color_mode || "brand") === "palette"

    // PLAN §7.4: simplify the panel "shape" to the main choices (Ring/Bar/
    // Icon). ASCII and the other variants move to Advanced.
    readonly property var panelShapeModel: [
        { text: i18n("Bar"),  value: "bar" },
        { text: i18n("Ring"), value: "circle" },
        { text: i18n("Icon (percent in tooltip)"), value: "minimal" }
    ]
    readonly property var densityModel: [
        { text: i18n("Comfortable"), value: "comfortable" },
        { text: i18n("Compact"), value: "compact" }
    ]
    readonly property bool _isCompact: (cfg_ui_density || "comfortable") === "compact"

    // Conservative migration (PLAN §10). We never decide "new user" by a single
    // option value. appearance_preset_version distinguishes:
    //   • absent (first run on this build) but other keys already set → existing
    //     install: keep saved values, just stamp the version;
    //   • absent and nothing set → truly fresh: apply the modern preset;
    //   • < current → migrate only safe equivalences.
    Component.onCompleted: {
        const hasExisting = (cfg_compact_style !== "" && cfg_compact_style !== undefined)
                         || (cfg_expanded_style !== "" && cfg_expanded_style !== undefined)
                         || (cfg_color_mode !== "" && cfg_color_mode !== undefined)
        if (!cfg_appearance_preset_version || cfg_appearance_preset_version < 1) {
            if (hasExisting) {
                // Carry over: map the legacy dense toggle into ui_density so the
                // new density control reflects reality, but don't clobber style.
                cfg_ui_density = cfg_expanded_dense ? "compact" : "comfortable"
            } else {
                page.resetToDefaults()
            }
            cfg_appearance_preset_version = 2
        }
    }

    // Wrap the whole config column in a ScrollView. The Plasma config dialog
    // gives us a fixed-height viewport, so without a scrollable container any
    // options below the fold (sliders for card radius, ASCII width, etc.) are
    // unreachable.
    ScrollView {
        id: scroll
        anchors.fill: parent
        // Constrain scrolling to vertical only — we want the column to use
        // the full available width, not to require horizontal panning.
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        contentWidth: availableWidth
        contentHeight: col.implicitHeight

        ColumnLayout {
            id: col
            // Bind to the viewport width (not ScrollView.contentWidth) so
            // Layout.fillWidth children inside the column actually fill.
            width: scroll.availableWidth
            spacing: 14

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

        // ── Main decisions first (PLAN §7.4) ─────────────────────────────
        // The handful of choices that matter most, with a live preview of the
        // REAL panel component. Low-level tweaks live in Advanced below.
        Kirigami.Heading { text: i18n("Look"); level: 3 }

        Label { text: i18n("Color source"); opacity: 0.75 }
        ComboBox {
            id: colorModeBox
            Layout.fillWidth: true
            model: page.colorModeModel
            textRole: "text"
            valueRole: "value"
            Component.onCompleted: {
                currentIndex = page.indexOfValue(model, cfg_color_mode || "brand")
                if (!cfg_color_mode || cfg_color_mode.length === 0)
                    cfg_color_mode = "brand"
            }
            onActivated: {
                cfg_color_mode = currentValue
                cfg_use_brand_colors = (currentValue === "brand")
            }
        }

        Label { text: i18n("Panel shape"); opacity: 0.7 }
        ComboBox {
            id: panelShapeBox
            Layout.fillWidth: true
            model: page.panelShapeModel
            textRole: "text"
            valueRole: "value"
            Component.onCompleted: {
                // Map the persisted compact_style to one of the simplified
                // shapes; anything else falls back to Bar.
                const s = (cfg_compact_style || "bar").toLowerCase()
                const v = (s === "circle" || s === "ring") ? "circle"
                          : (s === "minimal" || s === "text") ? "minimal" : "bar"
                currentIndex = page.indexOfValue(model, v)
            }
            onActivated: {
                cfg_compact_style = currentValue
                page.applyCompactStyleDefaults(currentValue)
            }
        }

        Label { text: i18n("Density"); opacity: 0.7 }
        ComboBox {
            id: densityBox
            Layout.fillWidth: true
            model: page.densityModel
            textRole: "text"
            valueRole: "value"
            Component.onCompleted: {
                const v = cfg_ui_density
                    || (cfg_expanded_dense ? "compact" : "comfortable")
                currentIndex = page.indexOfValue(model, v)
                cfg_ui_density = currentValue
            }
            onActivated: {
                cfg_ui_density = currentValue
                cfg_expanded_dense = (currentValue === "compact")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            CheckBox {
                text: i18n("Show percent")
                checked: cfg_compact_show_percent
                onToggled: cfg_compact_show_percent = checked
            }
            CheckBox {
                text: i18n("Show icon")
                checked: cfg_compact_show_icon
                onToggled: cfg_compact_show_icon = checked
            }
        }

        // Live preview using the real PanelQuotaIndicator.
        AppearancePreview {
            Layout.fillWidth: true
            compactStyle: cfg_compact_style || "bar"
            accent: {
                if ((cfg_color_mode || "brand") === "theme")
                    return Kirigami.Theme.highlightColor
                if ((cfg_color_mode || "brand") === "palette")
                    return (page.previewCols()[0] || Kirigami.Theme.highlightColor)
                return Qt.rgba(0.478, 0.412, 0.858, 1) // brand default
            }
            showIcon: cfg_compact_show_icon
            showPercent: cfg_compact_show_percent
            showName: cfg_compact_show_name
            barHeight: cfg_compact_bar_height
            circleSize: cfg_compact_circle_size
            asciiCells: cfg_ascii_width
        }

        Kirigami.Separator { Layout.fillWidth: true }

        // ── Advanced (PLAN §7.4): low-level tweaks, collapsed by default ──
        // Palette editor, exact widths/thicknesses, ASCII, borders. These stay
        // available for power users but no longer dominate the page.
        Button {
            text: advancedCol.expanded ? i18n("Hide advanced") : i18n("Show advanced")
            icon.name: advancedCol.expanded ? "go-up" : "go-down"
            flat: true
            onClicked: advancedCol.expanded = !advancedCol.expanded
        }

        ColumnLayout {
            id: advancedCol
            property bool expanded: false
            Layout.fillWidth: true
            visible: expanded
            spacing: 8

            // ── Palette editor (color source = palette) ─────────────────
            Kirigami.Heading {
                text: i18n("Color palette")
                level: 3
                visible: page.paletteMode
            }
            Label {
                visible: !page.paletteMode
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                opacity: 0.7
                text: i18n("Select “Color palette” under Color source to edit palettes.")
            }

        // Always-visible palette block (dimmed when not selected)
        Frame {
            Layout.fillWidth: true
            enabled: page.paletteMode
            opacity: page.paletteMode ? 1.0 : 0.45

            background: Rectangle {
                color: page.paletteMode
                       ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.08)
                       : Qt.rgba(0.5, 0.5, 0.5, 0.08)
                radius: 8
                border.color: page.paletteMode ? Kirigami.Theme.highlightColor : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
                border.width: 1
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: page.paletteMode
                          ? i18n("Pick a family, then a variant.")
                          : i18n("Select “Color palette” above to enable these options.")
                    opacity: 0.8
                }

                Label { text: i18n("Palette family"); opacity: 0.7 }
                ComboBox {
                    id: familyBox
                    Layout.fillWidth: true
                    model: page.familyModel
                    textRole: "text"
                    valueRole: "value"
                    Component.onCompleted: {
                        const fam = cfg_palette_family || "pastel"
                        currentIndex = page.indexOfValue(model, fam)
                        if (!cfg_palette_family) cfg_palette_family = "pastel"
                    }
                    onActivated: {
                        cfg_palette_family = currentValue
                        cfg_palette_variant = 0
                        variantBox.currentIndex = 0
                    }
                }

                Label { text: i18n("Variant"); opacity: 0.7 }
                ComboBox {
                    id: variantBox
                    Layout.fillWidth: true
                    model: {
                        const fam = cfg_palette_family || "pastel"
                        const list = page.familyVariants(fam)
                        const out = []
                        for (let i = 0; i < list.length; ++i)
                            out.push({ text: list[i].name, value: i })
                        return out
                    }
                    textRole: "text"
                    valueRole: "value"
                    Component.onCompleted: {
                        currentIndex = Math.min(cfg_palette_variant || 0, Math.max(0, count - 1))
                    }
                    onActivated: cfg_palette_variant = currentIndex
                }

                Label { text: i18n("Preview"); opacity: 0.7 }
                Row {
                    spacing: 6
                    Repeater {
                        model: page.previewCols()
                        delegate: Rectangle {
                            width: 32
                            height: 32
                            radius: 8
                            color: modelData
                            border.color: Qt.rgba(0, 0, 0, 0.25)
                            border.width: 1
                            ToolTip.visible: ma.containsMouse
                            ToolTip.text: modelData
                            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true }
                        }
                    }
                }
            }
        }

        Label {
            visible: (cfg_color_mode || "brand") === "theme"
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: i18n("All meters use your Plasma highlight color.")
        }

        Kirigami.Separator { Layout.fillWidth: true }

        // ── Panel ────────────────────────────────────────────────────
        Kirigami.Heading { text: i18n("Panel widget"); level: 3 }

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

        Label { text: i18n("Widget width: %1 px", cfg_compact_width); opacity: 0.7 }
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

        Kirigami.Heading { text: i18n("Popup (on click)"); level: 3 }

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
        } // advancedCol
        } // col
    }
}
