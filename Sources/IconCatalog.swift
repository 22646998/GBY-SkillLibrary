import Foundation

/// Kubai's Mixed swatch (site/src/lib/palette.ts). Standalone icons have a
/// stable name-based accent. The chooser additionally avoids adjacent repeats.
enum KubaiMixed {
    private static let colors: [UInt32] = [0x5393FF,0x8B5CF6,0xEC4899,0xF97316,0x22C55E]

    private static func index(_ name:String) -> Int {
        let hash = name.utf16.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        return Int(hash) % colors.count
    }

    static func rgb(_ name:String) -> UInt32 { colors[index(name)] }

    static func grid(_ names:[String],columns:Int) -> [UInt32] {
        precondition(columns > 0)
        var result = [UInt32]()
        result.reserveCapacity(names.count)
        for (i,name) in names.enumerated() {
            var hue = index(name)
            while (i % columns != 0 && colors[hue] == result[i-1]) ||
                    (i >= columns && colors[hue] == result[i-columns]) {
                hue = (hue + 1) % colors.count
            }
            result.append(colors[hue])
        }
        return result
    }
}

struct CardArtwork: Decodable, Sendable, Equatable {
    let file: String
    let size: CGFloat
    var cachedURL: URL?
    static let generic = CardArtwork(file:"puzzle-piece",size:64)

    static let cards: [String: CardArtwork] = {
        guard let url = Bundle.main.url(forResource:"cards",withExtension:"json",subdirectory:"Thiings"),
              let data = try? Data(contentsOf:url) else { return [:] }
        return (try? JSONDecoder().decode([String:CardArtwork].self,from:data)) ?? [:]
    }()
    static let byFile = Dictionary(cards.values.map { ($0.file,$0) }, uniquingKeysWith: { first,_ in first })

    static func artwork(for skill: Skill) -> CardArtwork? {
        cards[skill.name] ?? cards[skill.folder.lastPathComponent] ?? skill.guide.artworkFile.flatMap { byFile[$0] }
    }

    static let localImages: [String:CardArtwork] = {
        if !cards.isEmpty {return byFile}
        return Dictionary(uniqueKeysWithValues:IconCatalog.bundled.options.map {
            ($0.id,CardArtwork(file:$0.id,size:56))
        })
    }()

    static func localMatches(_ choices:[String:ThiingsMatcher.Choices]) -> [String:CardArtwork] {
        ThiingsMatcher.assign(choices) { localImages[$0] != nil }.compactMapValues { localImages[$0] }
    }
}

struct IconOption: Identifiable, Decodable, Sendable {
    let id: String
    let title: String
    let category: String
    let keywords: String
}

struct IconCatalog: Sendable {
    let options: [IconOption]
    let categories: [String]

    init(_ options: [IconOption]) {
        self.options = options
        categories = Set(options.map(\.category)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // Keep the search index out of the initial skill scan and load it once per process.
    static let bundled: IconCatalog = {
        guard let url = Bundle.main.url(forResource:"catalog",withExtension:"json",subdirectory:"Kubai"),
              let data = try? Data(contentsOf:url),
              let entries = try? JSONDecoder().decode([IconOption].self,from:data) else {
            return IconCatalog([])
        }
        return IconCatalog(entries)
    }()

    func matches(_ query: String, category: String) -> [IconOption] {
        let term = query.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        let pool = category.isEmpty ? options : options.filter { $0.category == category }
        guard !term.isEmpty else { return pool }
        let tokens = term.split { $0.isWhitespace || $0 == "-" || $0 == "_" }.map(String.init)
        guard !tokens.isEmpty else { return [] }
        var exact = [IconOption](), tagged = [IconOption](), named = [IconOption](), related = [IconOption]()
        for option in pool {
            if option.id == term || option.title == term {
                exact.append(option)
            } else if (" " + option.keywords + " ").contains(" " + term + " ") {
                tagged.append(option)
            } else if term == "ai" {
                continue
            } else if tokens.allSatisfy({ option.title.contains($0) || option.id.contains($0) }) {
                named.append(option)
            } else if tokens.allSatisfy({ option.keywords.contains($0) || option.category.contains($0)
                || option.title.contains($0) || option.id.contains($0) }) {
                related.append(option)
            }
        }
        return exact + tagged + named + related
    }
}
