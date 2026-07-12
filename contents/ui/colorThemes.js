.pragma library

// Palette families → list of named variants → color arrays (cycled per provider)
var families = {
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
        { name: "Earth Clay",  colors: ["#BC6C25", "#DDA15E", "#FEFAE0", "#606C38", "#283618", "#A3B18A"] },
        { name: "Earth Forest",colors: ["#2D6A4F", "#40916C", "#52B788", "#74C69D", "#95D5B2", "#1B4332"] },
        { name: "Earth Sand",  colors: ["#CB997E", "#DDBEA9", "#FFE8D6", "#B7B7A4", "#A5A58D", "#6B705C"] }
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
        { name: "Mono Cool",   colors: ["#F8F9FA", "#E9ECEF", "#DEE2E6", "#ADB5BD", "#6C757D", "#343A40"] },
        { name: "Mono Warm",   colors: ["#FAF3E0", "#E8D5B7", "#C7B198", "#A67C52", "#7D5A50", "#4A3728"] },
        { name: "Mono Ink",    colors: ["#E0E0E0", "#BDBDBD", "#9E9E9E", "#757575", "#616161", "#212121"] }
    ],
    "vibrant": [
        { name: "Vibrant Pop", colors: ["#EF476F", "#FFD166", "#06D6A0", "#118AB2", "#073B4C", "#9B5DE5"] },
        { name: "Vibrant Retro", colors: ["#FF6B6B", "#4ECDC4", "#FFE66D", "#1A535C", "#F7FFF7", "#FF9F1C"] }
    ]
}

var familyOrder = ["pastel", "neon", "earth", "ocean", "sunset", "mono", "vibrant"]

function familyList() {
    return familyOrder.slice()
}

function variants(family) {
    var list = families[family]
    if (!list) return []
    return list
}

function colors(family, variantIndex) {
    var list = families[family]
    if (!list || list.length === 0)
        return ["#7A69DB", "#E85A6A", "#FF6E33", "#10A37F", "#D97757", "#3B82F6"]
    var i = Math.max(0, Math.min(list.length - 1, variantIndex | 0))
    return list[i].colors.slice()
}

function variantName(family, variantIndex) {
    var list = families[family]
    if (!list || list.length === 0) return ""
    var i = Math.max(0, Math.min(list.length - 1, variantIndex | 0))
    return list[i].name
}

function colorAt(family, variantIndex, providerIndex) {
    var cols = colors(family, variantIndex)
    if (!cols.length) return "#7A69DB"
    var i = Math.abs(providerIndex | 0) % cols.length
    return cols[i]
}

function appearanceDefaults() {
    return {
        compact_style: "bar",
        compact_show_icon: true,
        compact_show_percent: true,
        compact_show_name: false,
        compact_width: 120,
        compact_bar_height: 6,
        compact_circle_size: 18,
        expanded_style: "cards",
        expanded_meter: "bar",
        expanded_show_resets: true,
        expanded_show_header: true,
        expanded_show_footer: true,
        expanded_width: 380,
        expanded_dense: false,
        use_brand_colors: true,
        show_border: true,
        card_radius: 8,
        ascii_width: 10,
        color_mode: "brand",
        palette_family: "pastel",
        palette_variant: 0
    }
}
