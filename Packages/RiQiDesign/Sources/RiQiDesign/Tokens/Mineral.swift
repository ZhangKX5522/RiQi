import SwiftUI

/// 矿物十色 —— 习惯唯一可选的颜色。不提供自由取色器，这是"克制统一"的底线。
///
/// 浅色（纸）与深色（墨 / 夜）拥有各自独立校准的双套预设：
/// - `color`（浸没面色）：浅色为清透淡彩矿物釉，深色为沉静低眩光暗彩矿物漆。
/// - `deep`（浸没字色）：同色相文字墨色（浅色深墨、深色淡釉白），全十色 WCAG AAA ≥ 8.4:1。
/// - `pigment`（小面积颜料色）：用于图标、日砖沉积层、热力马赛克与图表曲线，避免在浅底偏重或在暗底刺眼。
nonisolated public enum Mineral: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case celadon, indigoMist, wisteria, roseClay, ochre
    case moss, cinnabar, glacier, sandalwood, graphite

    public var id: String { rawValue }

    /// 兼容旧调用的颜料色 Hex。
    public var hex: (light: UInt32, dark: UInt32) { pigmentHex }

    /// 整条地层 / 档案封面的大面积浸没底色（浅色清透淡彩，深色沉静暗漆）。
    public var surfaceHex: (light: UInt32, dark: UInt32) {
        switch self {
        case .celadon:    (0xC6DDD5, 0x2B4840)
        case .indigoMist: (0xC6D2E3, 0x2C3C52)
        case .wisteria:   (0xD5CEE4, 0x3D3352)
        case .roseClay:   (0xE3CACA, 0x503434)
        case .ochre:      (0xE6D5B8, 0x4F3E24)
        case .moss:       (0xCFD8BA, 0x384426)
        case .cinnabar:   (0xE6C6BD, 0x543026)
        case .glacier:    (0xC2DAE2, 0x254450)
        case .sandalwood: (0xDCD0C4, 0x4A3B2E)
        case .graphite:   (0xD4D3CE, 0x393834)
        }
    }

    /// 被 `color` 浸没后的同色相文字色（浅色为深墨，深色为温润同色相浅釉）。
    public var inkTextHex: (light: UInt32, dark: UInt32) {
        switch self {
        case .celadon:    (0x1B3830, 0xD9EFE7)
        case .indigoMist: (0x1E2E45, 0xDCE6F5)
        case .wisteria:   (0x2F2445, 0xE7E0F4)
        case .roseClay:   (0x452222, 0xF4DFDF)
        case .ochre:      (0x423014, 0xF4E8D2)
        case .moss:       (0x2A3617, 0xE2EBD1)
        case .cinnabar:   (0x472017, 0xF5DDD7)
        case .glacier:    (0x173540, 0xD6ECF4)
        case .sandalwood: (0x3C2B1E, 0xEFE5DC)
        case .graphite:   (0x292826, 0xE6E5E0)
        }
    }

    /// 小面积图形颜料色：图标、墙面日砖、马赛克、图表线柱、色板砖。
    public var pigmentHex: (light: UInt32, dark: UInt32) {
        switch self {
        case .celadon:    (0x7DA89A, 0x618E80)
        case .indigoMist: (0x728BAE, 0x657EA3)
        case .wisteria:   (0x9182AC, 0x82739E)
        case .roseClay:   (0xBC8686, 0xA87575)
        case .ochre:      (0xC2995A, 0xAC874E)
        case .moss:       (0x8A9960, 0x7A8953)
        case .cinnabar:   (0xC0705B, 0xAC6350)
        case .glacier:    (0x70A3B5, 0x5B8C9E)
        case .sandalwood: (0xA28570, 0x917662)
        case .graphite:   (0x807F7A, 0x787772)
        }
    }

    /// 大面积浸没面色（地层、档案封面、流墨液面）。
    public var color: Color { Color(light: surfaceHex.light, dark: surfaceHex.dark) }

    /// 浸没文字色（同色相高对比度墨色：浅底深字，深底温润同色浅字）。
    public var deep: Color { Color(light: inkTextHex.light, dark: inkTextHex.dark) }

    /// 小面积颜料色（图标、日砖、热力图、Swift Charts、色板选择砖）。
    public var pigment: Color { Color(light: pigmentHex.light, dark: pigmentHex.dark) }

    public var chineseName: String {
        switch self {
        case .celadon: "青瓷"
        case .indigoMist: "黛蓝"
        case .wisteria: "雾紫"
        case .roseClay: "藕荷"
        case .ochre: "赭石"
        case .moss: "苔绿"
        case .cinnabar: "朱砂"
        case .glacier: "冰川"
        case .sandalwood: "檀褐"
        case .graphite: "石墨"
        }
    }

    public var englishName: String {
        switch self {
        case .celadon: "Celadon"
        case .indigoMist: "Indigo Mist"
        case .wisteria: "Wisteria"
        case .roseClay: "Rose Clay"
        case .ochre: "Ochre"
        case .moss: "Moss"
        case .cinnabar: "Cinnabar"
        case .glacier: "Glacier"
        case .sandalwood: "Sandalwood"
        case .graphite: "Graphite"
        }
    }

    /// 新建习惯时的默认分配顺序：跳色，保证相邻地层色相拉开。
    public static let assignmentOrder: [Mineral] = [
        .celadon, .cinnabar, .indigoMist, .ochre, .wisteria,
        .moss, .glacier, .roseClay, .sandalwood, .graphite
    ]

    public static func suggested(forIndex index: Int) -> Mineral {
        assignmentOrder[index % assignmentOrder.count]
    }
}
