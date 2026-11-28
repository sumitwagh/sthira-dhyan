import Foundation
import Observation

// MARK: - Persistent records

struct LessonRecord: Codable, Hashable {
    var done = false
    var at: Date?
    var quiz = false
    var ex = false
}

struct SessionRecord: Codable, Hashable, Identifiable {
    var id = UUID()
    var at: Date
    var min: Double
    var kind: String          // "guided" | "timer"
    var ref: String?
    var feel: String          // "long" | "right" | "more"
    var mood: Int?
}

struct JournalEntry: Codable, Hashable, Identifiable {
    var id = UUID().uuidString
    var at: Date
    var mood: Int?
    var text: String
    var min: Double?
}

struct ChallengeRecord: Codable, Hashable {
    var acc: Date?
    var done: Date?
}

struct TestRecord: Codable, Hashable {
    var at: Date
    var s: Int
    var t: Int
}

struct SoundChoice: Codable, Hashable {
    var music = "tanpura"
    var nature = "river"
}

struct Mix: Codable, Hashable {
    var voice = 0.9
    var music = 0.55
    var nature = 0.5
    var bell = 0.7
}

extension KeyedDecodingContainer {
    func v<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

struct AppState: Codable, Equatable {
    var onboarded = false
    var name = ""
    var exp = "never"
    var goals: [String] = []
    var avail = 10
    var tech = "breath"
    var tod = "morning"
    var reminderOn = true
    var reminderTime = "07:00"
    var weekly = 5
    var planMin = 5
    var planSince = Date()
    var planDismissed: Date?
    var lessons: [String: LessonRecord] = [:]
    var saved: [String] = []
    var sessions: [SessionRecord] = []
    var lastStep: [String: Int] = [:]
    var guidedPos: [String: Double] = [:]
    var badges: [String: Date] = [:]
    var wisdomRead: [String: Date] = [:]
    var wisdomQuiz: [String] = []
    var wisdomChal: [String: ChallengeRecord] = [:]
    var tests: [TestRecord] = []
    var sound = SoundChoice()
    var mix = Mix()
    var voiceName = "female"
    var daily: [String: Date] = [:]
    var haptics = true
    var journal: [JournalEntry] = []
    var lang = "mr"
    // sync bookkeeping (shared with the web app)
    var createdAt: Date?
    var prefsAt: Date?
    var resetAt: Date?
    var journalDeleted: [String: Date] = [:]

    init() {}

    enum CodingKeys: String, CodingKey {
        case onboarded, name, exp, goals, avail, tech, tod, reminderOn, reminderTime, weekly, planMin, planSince, planDismissed
        case lessons, saved, sessions, lastStep, guidedPos, badges, wisdomRead, wisdomQuiz, wisdomChal, tests, sound, mix, voiceName, daily, haptics, journal
        case createdAt, prefsAt, resetAt, journalDeleted, lang
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppState()
        onboarded = c.v(.onboarded, d.onboarded); name = c.v(.name, d.name); exp = c.v(.exp, d.exp)
        goals = c.v(.goals, d.goals); avail = c.v(.avail, d.avail); tech = c.v(.tech, d.tech); tod = c.v(.tod, d.tod)
        reminderOn = c.v(.reminderOn, d.reminderOn); reminderTime = c.v(.reminderTime, d.reminderTime); weekly = c.v(.weekly, d.weekly)
        planMin = c.v(.planMin, d.planMin); planSince = c.v(.planSince, d.planSince); planDismissed = c.v(.planDismissed, d.planDismissed)
        lessons = c.v(.lessons, d.lessons); saved = c.v(.saved, d.saved); sessions = c.v(.sessions, d.sessions)
        lastStep = c.v(.lastStep, d.lastStep); guidedPos = c.v(.guidedPos, d.guidedPos); badges = c.v(.badges, d.badges)
        wisdomRead = c.v(.wisdomRead, d.wisdomRead); wisdomQuiz = c.v(.wisdomQuiz, d.wisdomQuiz); wisdomChal = c.v(.wisdomChal, d.wisdomChal)
        tests = c.v(.tests, d.tests); sound = c.v(.sound, d.sound); mix = c.v(.mix, d.mix); voiceName = c.v(.voiceName, d.voiceName)
        daily = c.v(.daily, d.daily); haptics = c.v(.haptics, d.haptics); journal = c.v(.journal, d.journal)
        createdAt = c.v(.createdAt, d.createdAt); prefsAt = c.v(.prefsAt, d.prefsAt); resetAt = c.v(.resetAt, d.resetAt)
        journalDeleted = c.v(.journalDeleted, d.journalDeleted)
        lang = c.v(.lang, d.lang) == "en" ? "en" : "mr"
    }
}

// MARK: - Derived stats

struct Stats {
    var total = 0
    var streak = 0
    var bestStreak = 0
    var practicedToday = false
    var weekStart = Date()
    var weekDays = 0
    var weekMin = 0
    var monthDays = 0
    var lessonsDone = 0
    var xp = 0
    var count = 0
    var longest = 0.0
    var days: Set<String> = []
}

struct WisdomStats {
    var read = 0
    var total = 0
    var chalDone = 0
    var bestScore: (s: Int, t: Int)?
    var streak = 0
    var sourceComplete = false
    var perfect = false
}

struct Badge: Identifiable {
    let id: String
    let symbol: String
    let earned: @MainActor (Store) -> Bool
}

// MARK: - Store

@MainActor
@Observable
final class Store {
    var state: AppState {
        didSet {
            AppLang.current = state.lang
            scheduleSave()
            if !applyingRemote {
                editedAt = Date()
                UserDefaults.standard.set(editedAt?.timeIntervalSince1970 ?? 0, forKey: "sthira.editedAt")
                cloud.schedule()
            }
        }
    }
    var toast: String?
    let cloud: Cloud
    /// When this device last changed anything (used to decide whose settings win on sync).
    @ObservationIgnored private(set) var editedAt: Date?
    @ObservationIgnored private var applyingRemote = false

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("sthira-state.json")
    }

    init() {
        cloud = Cloud()
        if let data = try? Data(contentsOf: Store.fileURL),
           let s = try? JSONDecoder().decode(AppState.self, from: data) {
            state = s
        } else {
            state = AppState()
        }
        AppLang.current = state.lang
        let e = UserDefaults.standard.double(forKey: "sthira.editedAt")
        editedAt = e > 0 ? Date(timeIntervalSince1970: e) : nil
        cloud.store = self
    }

    /// Replaces local data with the merged copy from a sync, without counting it as a local edit.
    func applyRemote(_ s: AppState) {
        applyingRemote = true
        state = s
        applyingRemote = false
        editedAt = s.prefsAt
        UserDefaults.standard.set(editedAt?.timeIntervalSince1970 ?? 0, forKey: "sthira.editedAt")
    }

    /// After signing out: remove this account's data from the device (it stays in the cloud).
    func clearDeviceData() {
        var s = AppState()
        s.lang = state.lang
        applyRemote(s)
    }

    func deleteJournal(_ id: String) {
        state.journal.removeAll { $0.id == id }
        state.journalDeleted[id] = Date()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = state
        let url = Store.fileURL
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    func flash(_ message: String) {
        toast = message
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if self?.toast == message { self?.toast = nil }
        }
    }

    // MARK: Dates

    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 2
        return c
    }()

    static func dayKey(_ d: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func startOfWeek(_ d: Date = Date()) -> Date {
        let start = cal.startOfDay(for: d)
        let weekday = cal.component(.weekday, from: start)   // 1 = Sunday
        let back = (weekday + 5) % 7                          // Monday = 0
        return cal.date(byAdding: .day, value: -back, to: start) ?? start
    }

    // MARK: Stats

    var stats: Stats {
        var st = Stats()
        let ses = state.sessions
        st.total = Int(ses.reduce(0) { $0 + $1.min }.rounded())
        st.count = ses.count
        st.longest = ses.map(\.min).max() ?? 0
        st.days = Set(ses.map { Store.dayKey($0.at) })
        let cal = Store.cal
        var d = cal.startOfDay(for: Date())
        if !st.days.contains(Store.dayKey(d)) { d = cal.date(byAdding: .day, value: -1, to: d)! }
        while st.days.contains(Store.dayKey(d)) { st.streak += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
        st.practicedToday = st.days.contains(Store.dayKey(Date()))
        var run = 0; var prev: Date?
        for k in st.days.sorted() {
            guard let dd = Store.parseDay(k) else { continue }
            if let p = prev, cal.dateComponents([.day], from: p, to: dd).day == 1 { run += 1 } else { run = 1 }
            prev = dd; st.bestStreak = max(st.bestStreak, run)
        }
        st.weekStart = Store.startOfWeek()
        let wk = ses.filter { $0.at >= st.weekStart }
        st.weekDays = Set(wk.map { Store.dayKey($0.at) }).count
        st.weekMin = Int(wk.reduce(0) { $0 + $1.min }.rounded())
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        st.monthDays = Set(ses.filter { $0.at >= monthStart }.map { Store.dayKey($0.at) }).count
        st.lessonsDone = Content.course.lessons.filter { state.lessons[$0.id]?.done == true }.count
        st.xp = st.lessonsDone * 50 + st.total + state.journal.count * 10 + ses.count * 5
        return st
    }

    static func parseDay(_ k: String) -> Date? {
        let p = k.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    // MARK: Course progress

    func isDone(_ l: Lesson) -> Bool { state.lessons[l.id]?.done == true }

    enum LessonState { case done, next, locked }

    func lessonState(_ l: Lesson) -> LessonState {
        if isDone(l) { return .done }
        let all = Content.course.lessons
        guard let i = all.firstIndex(where: { $0.id == l.id }) else { return .locked }
        if i == 0 { return .next }
        return isDone(all[i - 1]) ? .next : .locked
    }

    func levelDone(_ n: Int) -> Bool { Content.lessons(level: n).allSatisfy { isDone($0) } }

    var nextLesson: Lesson? { Content.course.lessons.first { !isDone($0) } }

    func completeLesson(_ id: String) {
        var r = state.lessons[id] ?? LessonRecord()
        r.done = true; r.at = Date()
        state.lessons[id] = r
        state.lastStep[id] = nil
        checkBadges()
    }

    func toggleSaved(_ id: String) {
        if let i = state.saved.firstIndex(of: id) { state.saved.remove(at: i) } else { state.saved.append(id) }
    }

    // MARK: Plan

    static let durations = [5, 10, 15, 20, 30, 45]

    func planInit() {
        var m = 5
        if state.exp == "some" { m = min(10, state.avail) }
        if state.exp == "regular" { m = min(15, state.avail) }
        state.planMin = max(5, m); state.planSince = Date(); state.planDismissed = nil
    }

    var planSuggestion: (a: Int, b: Int)? {
        let m = state.planMin
        guard let n = Store.durations.first(where: { $0 > m }), n <= max(state.avail, m) else { return nil }
        if let d = state.planDismissed, Date().timeIntervalSince(d) < 3 * 86400 { return nil }
        let recent = state.sessions.filter { $0.at >= state.planSince && $0.min >= Double(m) * 0.8 }
        guard recent.count >= 4, !recent.contains(where: { $0.feel == "long" }),
              Set(recent.map { Store.dayKey($0.at) }).count >= 3 else { return nil }
        return (m, n)
    }

    // MARK: Sessions

    func logSession(min: Double, kind: String, ref: String?, feel: String, mood: Int?, note: String) {
        let now = Date()
        state.sessions.append(SessionRecord(at: now, min: min, kind: kind, ref: ref, feel: feel, mood: mood))
        if state.sessions.count > 2000 { state.sessions.removeFirst(state.sessions.count - 2000) }
        if feel == "long", state.planMin > 5 {
            state.planMin = Store.durations.last(where: { $0 < state.planMin }) ?? 5
            state.planSince = now
        }
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if mood != nil || !text.isEmpty {
            state.journal.append(JournalEntry(at: now, mood: mood, text: text, min: min))
        }
        checkBadges()
    }

    // MARK: Wisdom

    var dailyWisdom: WisdomLesson {
        let all = Content.wisdom.lessons
        let n = Int(Store.cal.startOfDay(for: Date()).timeIntervalSince1970 / 86400)
        return all[((n % all.count) + all.count) % all.count]
    }

    var wisdomStats: WisdomStats {
        var w = WisdomStats()
        let all = Content.wisdom.lessons
        w.total = all.count
        w.read = all.filter { state.wisdomRead[$0.id] != nil }.count
        w.chalDone = state.wisdomChal.values.filter { $0.done != nil }.count
        if let best = state.tests.max(by: { Double($0.s) / Double(max($0.t, 1)) < Double($1.s) / Double(max($1.t, 1)) }) {
            w.bestScore = (best.s, best.t)
        }
        var days = Set(state.wisdomRead.values.map { Store.dayKey($0) })
        state.wisdomChal.values.compactMap(\.done).forEach { days.insert(Store.dayKey($0)) }
        state.tests.forEach { days.insert(Store.dayKey($0.at)) }
        var d = Store.cal.startOfDay(for: Date())
        if !days.contains(Store.dayKey(d)) { d = Store.cal.date(byAdding: .day, value: -1, to: d)! }
        while days.contains(Store.dayKey(d)) { w.streak += 1; d = Store.cal.date(byAdding: .day, value: -1, to: d)! }
        w.sourceComplete = Content.srcOrder.contains { s in all.filter { $0.src == s }.allSatisfy { state.wisdomRead[$0.id] != nil } }
        w.perfect = state.tests.contains { $0.s == $0.t && $0.t >= 3 }
        return w
    }

    func markWisdomRead(_ id: String) {
        if state.wisdomRead[id] == nil { state.wisdomRead[id] = Date() }
        checkBadges()
    }

    // MARK: Badges

    static let badges: [Badge] = [
        Badge(id: "first", symbol: "figure.mind.and.body") { $0.stats.count >= 1 },
        Badge(id: "three", symbol: "sun.max") { $0.stats.streak >= 3 },
        Badge(id: "seven", symbol: "sun.max.fill") { $0.stats.streak >= 7 },
        Badge(id: "ten", symbol: "figure.mind.and.body") { $0.stats.count >= 10 },
        Badge(id: "60", symbol: "leaf") { $0.stats.total >= 60 },
        Badge(id: "300", symbol: "leaf.fill") { $0.stats.total >= 300 },
        Badge(id: "1000", symbol: "tree") { $0.stats.total >= 1000 },
        Badge(id: "long", symbol: "clock") { $0.stats.longest >= 20 },
        Badge(id: "lesson", symbol: "book") { $0.stats.lessonsDone >= 1 },
        Badge(id: "lv1", symbol: "rosette") { $0.levelDone(1) },
        Badge(id: "lv2", symbol: "rosette") { $0.levelDone(2) },
        Badge(id: "lv3", symbol: "rosette") { $0.levelDone(3) },
        Badge(id: "lv4", symbol: "rosette") { $0.levelDone(4) },
        Badge(id: "lv5", symbol: "rosette") { $0.levelDone(5) },
        Badge(id: "chal7", symbol: "checkmark.seal") { $0.state.daily.count >= 7 },
        Badge(id: "voice", symbol: "speaker.wave.2") { $0.state.sessions.contains { $0.kind == "guided" } },
        Badge(id: "journal", symbol: "pencil") { !$0.state.journal.isEmpty },
        Badge(id: "wfirst", symbol: "flame") { $0.wisdomStats.read >= 1 },
        Badge(id: "wten", symbol: "flame.fill") { $0.wisdomStats.read >= 10 },
        Badge(id: "wsrc", symbol: "books.vertical") { $0.wisdomStats.sourceComplete },
        Badge(id: "wall", symbol: "crown") { $0.wisdomStats.read >= Content.wisdom.lessons.count },
        Badge(id: "wchal", symbol: "sun.horizon") { $0.wisdomStats.chalDone >= 5 },
        Badge(id: "wtest", symbol: "star.circle") { $0.wisdomStats.perfect }
    ]

    func checkBadges() {
        for b in Store.badges where state.badges[b.id] == nil && b.earned(self) {
            state.badges[b.id] = Date()
            flash(T("new_badge", ["b": T("b_" + b.id)]))
        }
    }

    // MARK: Rewards (unlockable soundscapes)

    static let rewards: [String: (lvl: Int?, streak: Int?)] = [
        "bansuri": (1, nil), "waterfall": (nil, 3), "ocean": (2, nil), "nad": (nil, 7)
    ]

    func unlocked(_ sound: String) -> Bool {
        guard let r = Store.rewards[sound] else { return true }
        if let l = r.lvl { return levelDone(l) }
        if let s = r.streak { return stats.bestStreak >= s }
        return true
    }

    func rewardHint(_ sound: String) -> String {
        guard let r = Store.rewards[sound] else { return "" }
        if let l = r.lvl { return T("rw_lvl", ["n": l]) }
        return T("rw_streak", ["n": r.streak ?? 0])
    }

    // MARK: Reset

    func resetAll() {
        var s = AppState()
        s.lang = state.lang
        s.resetAt = Date()
        state = s
    }
}
