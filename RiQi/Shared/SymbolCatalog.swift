import Foundation

/// 精选 ~120 枚 SF Symbols（按分类整理，绝不混用 Emoji，设计指南 §5）。
enum SymbolCatalog {
    struct Category: Identifiable {
        let id: String
        let title: String
        let symbols: [String]
    }

    static let categories: [Category] = [
        Category(id: "mind", title: "身心", symbols: [
            "wind", "leaf", "sparkles", "brain.head.profile", "heart",
            "lungs", "eye", "ear", "hand.raised", "hands.sparkles",
            "figure.mind.and.body", "moon.stars", "bed.double", "sun.horizon", "sunrise",
            "sunset", "cloud", "flame", "circle.dotted", "yin.yang"
        ]),
        Category(id: "move", title: "运动", symbols: [
            "figure.run", "figure.walk", "figure.flexibility", "figure.yoga", "figure.core.training",
            "figure.strengthtraining.traditional", "figure.pool.swim", "figure.outdoor.cycle",
            "figure.hiking", "figure.jumprope", "figure.pilates", "figure.dance",
            "dumbbell", "bicycle", "shoeprints.fill", "stopwatch", "bolt",
            "figure.stair.stepper", "figure.elliptical", "figure.rowing"
        ]),
        Category(id: "study", title: "阅读", symbols: [
            "book.closed", "book", "books.vertical", "text.book.closed", "newspaper",
            "doc.plaintext", "character.book.closed", "graduationcap", "backpack", "globe",
            "translate", "headphones", "waveform", "mic", "magnifyingglass",
            "lightbulb", "function", "chevron.left.forwardslash.chevron.right", "terminal", "cpu"
        ]),
        Category(id: "create", title: "创作", symbols: [
            "pencil.line", "pencil.and.outline", "highlighter", "paintbrush", "paintpalette",
            "camera", "photo", "film", "music.note", "guitars",
            "pianokeys", "tuningfork", "scissors", "ruler", "compass.drawing",
            "square.and.pencil", "note.text", "tray.full", "folder", "bookmark"
        ]),
        Category(id: "nourish", title: "饮食", symbols: [
            "drop", "cup.and.saucer", "mug", "wineglass", "fork.knife",
            "carrot", "fish", "apple.logo", "takeoutbag.and.cup.and.straw", "waterbottle",
            "pills", "cross.case", "bandage", "mouth", "comb",
            "shower", "bathtub", "washer", "house", "sofa"
        ]),
        Category(id: "life", title: "生活", symbols: [
            "briefcase", "clock", "alarm", "calendar", "hourglass",
            "timer", "phone.down", "iphone.slash", "bell.slash", "wifi.slash",
            "airplane", "tram", "car", "map", "mappin.and.ellipse",
            "creditcard", "banknote", "chart.line.uptrend.xyaxis", "person.2", "bubble.left"
        ])
    ]

    static var allSymbols: [String] {
        categories.flatMap(\.symbols)
    }
}
