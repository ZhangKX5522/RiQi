import Foundation
import Observation
import RiQiCore

/// 古诗词一言数据模型（接口源自 https://github.com/xenv/gushici → https://v1.jinrishici.com/all.json）。
nonisolated struct PoemVerse: Codable, Equatable, Sendable {
    var content: String
    var origin: String
    var author: String
    var category: String

    var attribution: String {
        if author.isEmpty && origin.isEmpty { return "" }
        if author.isEmpty { return "《\(origin)》" }
        if origin.isEmpty { return author }
        return "\(author) · 《\(origin)》"
    }
}

/// 古诗词服务：每日缓存一条来自 xenv/gushici 的诗词，支持离线静雅兜底与轻点换一首。
@Observable
final class PoetryService {
    static let shared = PoetryService()

    private static let endpoint = URL(string: "https://v1.jinrishici.com/all.json")!
    private static let cacheVerseKey = "riqi.poetry.cachedVerse"
    private static let cacheDayKey = "riqi.poetry.cachedDay"

    private static let fallbacks: [PoemVerse] = [
        PoemVerse(content: "行到水穷处，坐看云起时。", origin: "终南别业", author: "王维", category: "古诗文-山水"),
        PoemVerse(content: "采菊东篱下，悠然见南山。", origin: "饮酒·其五", author: "陶渊明", category: "古诗文-田园"),
        PoemVerse(content: "山光悦鸟性，潭影空人心。", origin: "题破山寺后禅院", author: "常建", category: "古诗文-山水"),
        PoemVerse(content: "竹杖芒鞋轻胜马，谁怕？一蓑烟雨任平生。", origin: "定风波", author: "苏轼", category: "古诗文-抒怀"),
        PoemVerse(content: "静故了群动，空故纳万境。", origin: "送参寥师", author: "苏轼", category: "古诗文-哲理"),
        PoemVerse(content: "松风吹解带，山月照弹琴。", origin: "酬张少府", author: "王维", category: "古诗文-山水")
    ]

    var verse: PoemVerse
    var isRefreshing = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.cacheVerseKey),
           let cached = try? JSONDecoder().decode(PoemVerse.self, from: data) {
            self.verse = cached
        } else {
            let dayIdx = abs(DayCalendar.calendar.ordinality(of: .day, in: .year, for: .now) ?? 0)
            self.verse = Self.fallbacks[dayIdx % Self.fallbacks.count]
        }
    }

    /// 每日首次进入自动从 xenv/gushici 拉取当日诗词；若当日已缓存则零网络延迟。
    func loadTodayIfNeeded() async {
        let today = DayCalendar.dayKey(offset: 0)
        if UserDefaults.standard.string(forKey: Self.cacheDayKey) == today,
           UserDefaults.standard.data(forKey: Self.cacheVerseKey) != nil {
            return
        }
        await fetchNewVerse()
    }

    /// 轻点刷新一首新诗词。
    func fetchNewVerse() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        var request = URLRequest(url: Self.endpoint)
        request.timeoutInterval = 6
        request.cachePolicy = .reloadIgnoringLocalCacheData

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                cycleFallback()
                return
            }
            let decoded = try JSONDecoder().decode(PoemVerse.self, from: data)
            let cleaned = PoemVerse(
                content: decoded.content.trimmingCharacters(in: .whitespacesAndNewlines),
                origin: decoded.origin.trimmingCharacters(in: .whitespacesAndNewlines),
                author: decoded.author.trimmingCharacters(in: .whitespacesAndNewlines),
                category: decoded.category
            )
            guard !cleaned.content.isEmpty else {
                cycleFallback()
                return
            }
            verse = cleaned
            if let encoded = try? JSONEncoder().encode(cleaned) {
                UserDefaults.standard.set(encoded, forKey: Self.cacheVerseKey)
                UserDefaults.standard.set(DayCalendar.dayKey(offset: 0), forKey: Self.cacheDayKey)
            }
        } catch {
            cycleFallback()
        }
    }

    private func cycleFallback() {
        if let idx = Self.fallbacks.firstIndex(of: verse) {
            verse = Self.fallbacks[(idx + 1) % Self.fallbacks.count]
        } else {
            verse = Self.fallbacks[0]
        }
    }
}
