import Foundation

// MARK: - Course

struct Course: Codable {
    let levels: [Level]
    let books: [Book]
    let lessons: [Lesson]
}

struct Level: Codable, Identifiable, Hashable {
    let n: Int
    let name: String
    let sub: String
    let desc: String
    var id: Int { n }
}

struct Book: Codable, Hashable {
    let t: String
    let a: String
    let lvl: Int
}

struct GuidedRef: Codable, Hashable {
    let script: String
    let min: Double
}

struct SourceVerse: Codable, Hashable {
    let verse: String
    let ref: String
    let tr: String
}

struct Example: Codable, Hashable {
    let title: String
    let text: String
}

struct Mistake: Codable, Hashable {
    let m: String
    let f: String
}

struct Quiz: Codable, Hashable {
    let q: String
    let opts: [String]
    let a: Int
    let why: String
}

struct Lesson: Codable, Identifiable, Hashable {
    let id: String
    let lvl: Int
    let demo: String
    let guided: GuidedRef
    let wisdom: String?
    let title: String
    let source: SourceVerse?
    let intro: String
    let objectives: [String]
    let concept: [String]
    let example: Example
    let steps: [String]
    let daily: String
    let tips: [String]
    let mistakes: [Mistake]
    let reflect: String
    let assignment: String
    let quiz: Quiz
    let safety: [String]?
}

// MARK: - Guided scripts

struct ScriptPhase: Codable, Hashable {
    let text: String
    let dur: Double
    let phase: String
}

struct ScriptPart: Codable, Hashable {
    let script: String
    let min: Double
}

struct Script: Codable {
    let kind: String
    let name: String
    let open: [String]?
    let pool: [String]?
    let close: [String]?
    let remind: [String]?
    let cycle: [ScriptPhase]?
    let voiced: Int?
    let every: Int?
    let parts: [ScriptPart]?
    let sparse: Bool?
    let ordered: Bool?
}

// MARK: - Wisdom

struct WisdomSource: Codable, Hashable {
    let name: String
    let about: String
}

struct RelatedVerse: Codable, Hashable {
    let ref: String
    let verse: String
    let tr: String
}

struct WisdomLesson: Codable, Identifiable, Hashable {
    let id: String
    let src: String
    let cat: String
    let title: String
    let ref: String
    let verse: String?
    let storyNote: String?
    let tr: String
    let related: RelatedVerse?
    let explain: String
    let modern: String
    let steps: [String]
    let example: Example
    let benefits: [String]
    let challenge: String
    let quiz: Quiz
    let med: GuidedRef?
}

struct Wisdom: Codable {
    let cats: [String: String]
    let srcs: [String: WisdomSource]
    let lessons: [WisdomLesson]
}

struct Technique: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let purpose: String
    let level: String
    let tags: [String]
}

struct Clip: Codable {
    let pack: String
    let start: Double
    let dur: Double
}

struct StringTable: Codable {
    let s: [String: String]
    let a: [String: [String]]
}

// MARK: - Loader

/// The app's current language ("mr" or "en"). Kept in sync with AppState.lang by the Store.
enum AppLang {
    static var current = "mr"
    static var isEN: Bool { current == "en" }
    static var locale: Locale { Locale(identifier: isEN ? "en_IN" : "mr_IN") }
}

enum Content {
    // Marathi originals + English versions (generated from the web app's src/en overlays).
    private static let courseMR: Course = load("course")
    private static let courseEN: Course = load("course-en")
    private static let scriptsMR: [String: Script] = load("scripts")
    private static let scriptsEN: [String: Script] = load("scripts-en")
    private static let wisdomMR: Wisdom = load("wisdom")
    private static let wisdomEN: Wisdom = load("wisdom-en")
    private static let techniquesMR: [Technique] = load("techniques")
    private static let techniquesEN: [Technique] = load("techniques-en")
    static let stringsMR: StringTable = load("strings")
    static let stringsEN: StringTable = load("strings-en")
    static let voices: [String: [String: Clip]] = load("voices")

    static var course: Course { AppLang.isEN ? courseEN : courseMR }
    static var scripts: [String: Script] { AppLang.isEN ? scriptsEN : scriptsMR }
    static var wisdom: Wisdom { AppLang.isEN ? wisdomEN : wisdomMR }
    static var techniques: [Technique] { AppLang.isEN ? techniquesEN : techniquesMR }

    static let catOrder = ["jeevan", "atma", "karma", "yoga", "arogya", "neeti", "adhyatma"]
    static let srcOrder = ["gita", "veda", "ramayana", "mahabharata", "chanakya", "yoga", "ayurveda"]

    static func lesson(_ id: String) -> Lesson? { course.lessons.first { $0.id == id } }
    static func lessons(level n: Int) -> [Lesson] { course.lessons.filter { $0.lvl == n } }
    static func wisdomLesson(_ id: String) -> WisdomLesson? { wisdom.lessons.first { $0.id == id } }
    static func script(_ key: String) -> Script { scripts[key] ?? scripts["settle"]! }

    private static func load<T: Decodable>(_ name: String) -> T {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            fatalError("Missing bundled resource \(name).json")
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { fatalError("Could not decode \(name).json: \(error)") }
    }
}

// MARK: - Marathi text helpers

/// Converts Western digits to Devanagari digits (०१२३४५६७८९) in Marathi; unchanged in English.
func D(_ value: Any) -> String {
    if AppLang.isEN { return String(describing: value) }
    let digits: [Character] = ["०", "१", "२", "३", "४", "५", "६", "७", "८", "९"]
    var out = ""
    for ch in String(describing: value) {
        if let n = ch.wholeNumberValue, ch.isASCII { out.append(digits[n]) } else { out.append(ch) }
    }
    return out
}

/// Looks up a Marathi UI string and fills {placeholders} (numbers become Devanagari).
func T(_ key: String, _ args: [String: Any] = [:]) -> String {
    var s = (AppLang.isEN ? Content.stringsEN.s[key] : nil) ?? Content.stringsMR.s[key] ?? key
    for (k, v) in args { s = s.replacingOccurrences(of: "{\(k)}", with: D(v)) }
    return s
}

func TA(_ key: String) -> [String] { (AppLang.isEN ? Content.stringsEN.a[key] : nil) ?? Content.stringsMR.a[key] ?? [] }

func clock(_ seconds: Double) -> String {
    let s = max(0, Int(seconds.rounded()))
    return D(String(format: "%d:%02d", s / 60, s % 60))
}

func firstSentence(_ s: String) -> String {
    if let r = s.range(of: #"^.*?[.।?!](\s|$)"#, options: .regularExpression) {
        return String(s[r]).trimmingCharacters(in: .whitespaces)
    }
    return s
}
