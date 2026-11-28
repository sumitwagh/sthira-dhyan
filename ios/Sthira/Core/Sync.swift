import Foundation
import Security

// Cloud sync with the website (Supabase: email/password auth + one `sthira_sync` row per user).
// The cloud copy uses the web app's JSON shape; this file converts to and from AppState and
// merges with the same rules as the web (src/sync.js) — keep them in step.

// MARK: - Merge rules

enum SyncMerge {
    private static func ms(_ d: Date?) -> Double { d.map { ($0.timeIntervalSince1970 * 1000).rounded() } ?? 0 }
    private static func earliest(_ a: Date?, _ b: Date?) -> Date? {
        guard let a else { return b }; guard let b else { return a }; return min(a, b)
    }
    private static func earliestMap(_ a: [String: Date], _ b: [String: Date]) -> [String: Date] {
        a.merging(b) { min($0, $1) }
    }

    /// Only what happened after a reset survives from the copy that didn't see the reset.
    private static func since(_ s: AppState, _ r: Date) -> AppState {
        var o = AppState()
        o.sessions = s.sessions.filter { $0.at > r }
        o.journal = s.journal.filter { $0.at > r }
        return o
    }

    static func merge(_ local: AppState, _ remote: AppState) -> AppState {
        var a = local, b = remote
        let ra = ms(a.resetAt), rb = ms(b.resetAt)
        if ra != rb {
            if ra > rb { b = since(b, a.resetAt!) } else { a = since(a, b.resetAt!) }
        }
        // Settings come from the copy edited last, but a set-up copy always beats a fresh one.
        let aNewer = a.onboarded != b.onboarded ? a.onboarded : ms(a.prefsAt) >= ms(b.prefsAt)
        var o = aNewer ? a : b
        o.onboarded = a.onboarded || b.onboarded
        o.createdAt = earliest(a.createdAt, b.createdAt)
        o.prefsAt = [a.prefsAt, b.prefsAt].compactMap { $0 }.max()
        o.resetAt = [a.resetAt, b.resetAt].compactMap { $0 }.max()

        var seen = Set<String>(); var ses: [SessionRecord] = []
        for s in a.sessions + b.sessions {
            let k = "\(Int64(ms(s.at)))|\(s.kind)"
            if seen.insert(k).inserted { ses.append(s) }
        }
        o.sessions = ses.sorted { $0.at < $1.at }

        var lessons: [String: LessonRecord] = [:]
        for id in Set(a.lessons.keys).union(b.lessons.keys) {
            let x = a.lessons[id] ?? LessonRecord(), y = b.lessons[id] ?? LessonRecord()
            var r = LessonRecord()
            r.done = x.done || y.done
            r.at = earliest(x.done ? x.at : nil, y.done ? y.at : nil)
            r.quiz = x.quiz || y.quiz
            r.ex = x.ex || y.ex
            lessons[id] = r
        }
        o.lessons = lessons
        o.badges = earliestMap(a.badges, b.badges)
        o.daily = earliestMap(a.daily, b.daily)
        o.wisdomRead = earliestMap(a.wisdomRead, b.wisdomRead)
        o.wisdomQuiz = Array(Set(a.wisdomQuiz).union(b.wisdomQuiz)).sorted()
        var chal: [String: ChallengeRecord] = [:]
        for id in Set(a.wisdomChal.keys).union(b.wisdomChal.keys) {
            let x = a.wisdomChal[id] ?? ChallengeRecord(), y = b.wisdomChal[id] ?? ChallengeRecord()
            chal[id] = ChallengeRecord(acc: earliest(x.acc, y.acc), done: earliest(x.done, y.done))
        }
        o.wisdomChal = chal
        var tseen = Set<String>(); var tests: [TestRecord] = []
        for t in a.tests + b.tests where tseen.insert("\(Int64(ms(t.at)))|\(t.s)|\(t.t)").inserted { tests.append(t) }
        o.tests = Array(tests.sorted { $0.at < $1.at }.suffix(200))

        o.journalDeleted = a.journalDeleted.merging(b.journalDeleted) { max($0, $1) }
        var jseen = Set<String>(); var entries: [JournalEntry] = []
        for e in a.journal + b.journal where o.journalDeleted[e.id] == nil && jseen.insert(e.id).inserted { entries.append(e) }
        o.journal = entries.sorted { $0.at < $1.at }
        return o
    }
}

// MARK: - Web JSON shape <-> AppState

enum WebDoc {
    private static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }
    private static func date(_ v: Any?) -> Date? {
        guard let n = (v as? NSNumber)?.doubleValue, n > 0 else { return nil }
        return Date(timeIntervalSince1970: n / 1000)
    }
    private static func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
    private static func int(_ v: Any?) -> Int? { (v as? NSNumber)?.intValue }
    private static func bool(_ v: Any?) -> Bool { (v as? NSNumber)?.boolValue ?? false }
    private static func str(_ v: Any?) -> String? { v as? String }
    private static func dict(_ v: Any?) -> [String: Any] { v as? [String: Any] ?? [:] }
    private static func n(_ d: Double) -> Any { d == d.rounded() && abs(d) < 1e15 ? Int64(d) as Any : d as Any }
    private static func dates(_ v: Any?) -> [String: Date] { dict(v).compactMapValues { date($0) } }
    private static func out(_ m: [String: Date]) -> [String: Any] { m.mapValues { ms($0) as Any } }

    static func fromWeb(_ S: [String: Any], _ J: [String: Any]) -> AppState {
        var s = AppState()
        let p = dict(S["profile"])
        s.onboarded = bool(p["onboarded"])
        s.name = str(p["name"]) ?? ""
        s.exp = str(p["exp"]) ?? s.exp
        s.goals = p["goals"] as? [String] ?? []
        s.avail = int(p["avail"]) ?? s.avail
        s.tech = str(p["tech"]) ?? s.tech
        s.tod = str(p["tod"]) ?? s.tod
        s.createdAt = date(p["createdAt"])
        s.lang = str(p["lang"]) == "en" ? "en" : "mr"
        let rem = dict(S["reminder"])
        if rem["on"] != nil { s.reminderOn = bool(rem["on"]) }
        s.reminderTime = str(rem["time"]) ?? s.reminderTime
        s.weekly = int(S["weekly"]) ?? s.weekly
        let plan = dict(S["plan"])
        s.planMin = int(plan["min"]) ?? s.planMin
        s.planSince = date(plan["since"]) ?? s.planSince
        s.planDismissed = date(plan["dismissedAt"])
        for (id, v) in dict(S["lessons"]) {
            let r = dict(v)
            s.lessons[id] = LessonRecord(done: bool(r["done"]), at: date(r["at"]), quiz: bool(r["quiz"]), ex: bool(r["ex"]))
        }
        s.saved = S["saved"] as? [String] ?? []
        s.sessions = (S["sessions"] as? [Any] ?? []).compactMap { x in
            let d = dict(x)
            guard let at = date(d["at"]), let m = num(d["min"]) else { return nil }
            return SessionRecord(at: at, min: m, kind: str(d["kind"]) ?? "guided", ref: str(d["ref"]), feel: str(d["feel"]) ?? "right", mood: int(d["mood"]))
        }
        s.guidedPos = dict(S["guidedPos"]).compactMapValues { num($0) }
        s.badges = dates(S["badges"])
        let w = dict(S["wisdom"])
        s.wisdomRead = dates(w["read"])
        s.wisdomQuiz = dict(w["quiz"]).filter { bool($0.value) }.map(\.key).sorted()
        s.wisdomChal = dict(w["chal"]).mapValues { v in let c = dict(v); return ChallengeRecord(acc: date(c["acc"]), done: date(c["done"])) }
        s.tests = (w["tests"] as? [Any] ?? []).compactMap { x in
            let d = dict(x); guard let at = date(d["at"]) else { return nil }
            return TestRecord(at: at, s: int(d["s"]) ?? 0, t: int(d["t"]) ?? 0)
        }
        let snd = dict(S["sound"])
        s.sound = SoundChoice(music: str(snd["music"]) ?? "tanpura", nature: str(snd["nature"]) ?? "river")
        let mx = dict(S["mix"])
        func lvl(_ k: String, _ d: Double) -> Double { num(mx[k]).map { min(1, max(0, $0 / 100)) } ?? d }
        s.mix = Mix(voice: lvl("voice", 0.9), music: lvl("music", 0.55), nature: lvl("nature", 0.5), bell: lvl("bell", 0.7))
        s.voiceName = str(S["voiceName"]) ?? "female"
        s.daily = dates(S["daily"])
        if S["haptics"] != nil { s.haptics = bool(S["haptics"]) }
        s.lastStep = dict(S["iosLastStep"]).compactMapValues { int($0) }
        s.prefsAt = date(S["prefsAt"])
        s.resetAt = date(S["resetAt"])
        s.journal = (J["entries"] as? [Any] ?? []).compactMap { x in
            let d = dict(x); guard let at = date(d["at"]) else { return nil }
            let id = str(d["id"]) ?? (d["id"].map { "\($0)" } ?? UUID().uuidString)
            return JournalEntry(id: id, at: at, mood: int(d["mood"]), text: str(d["text"]) ?? "", min: num(d["min"]))
        }
        s.journalDeleted = dates(J["deleted"])
        return s
    }

    /// Builds the web-shaped copy, starting from the last cloud copy so web-only settings (theme etc.) survive.
    static func toWeb(_ s: AppState, baseS: [String: Any], baseJ: [String: Any]) -> (S: [String: Any], J: [String: Any]) {
        var S = baseS
        var p = dict(S["profile"])
        p["onboarded"] = s.onboarded; p["name"] = s.name; p["exp"] = s.exp; p["goals"] = s.goals
        p["avail"] = s.avail; p["tech"] = s.tech; p["tod"] = s.tod
        p["lang"] = s.lang
        if let c = s.createdAt { p["createdAt"] = ms(c) }
        S["profile"] = p
        if S["v"] == nil { S["v"] = 1 }
        if S["cv"] == nil { S["cv"] = 2 }
        S["reminder"] = ["on": s.reminderOn, "time": s.reminderTime] as [String: Any]
        S["weekly"] = s.weekly
        S["plan"] = ["min": s.planMin, "since": ms(s.planSince), "dismissedAt": s.planDismissed.map { ms($0) } ?? 0] as [String: Any]
        S["lessons"] = s.lessons.mapValues { r -> [String: Any] in
            var o: [String: Any] = [:]
            if r.done { o["done"] = true; if let at = r.at { o["at"] = ms(at) } }
            if r.quiz { o["quiz"] = true }
            if r.ex { o["ex"] = true }
            return o
        }
        S["saved"] = s.saved
        S["sessions"] = s.sessions.map { x -> [String: Any] in
            ["at": ms(x.at), "min": n(x.min), "kind": x.kind, "ref": x.ref.map { $0 as Any } ?? NSNull(), "feel": x.feel, "mood": x.mood.map { $0 as Any } ?? NSNull()]
        }
        S["guidedPos"] = s.guidedPos.mapValues { n($0) }
        S["badges"] = out(s.badges)
        var w = dict(S["wisdom"])
        w["read"] = out(s.wisdomRead)
        w["quiz"] = s.wisdomQuiz.reduce(into: [String: Any]()) { $0[$1] = true }
        w["chal"] = s.wisdomChal.mapValues { c -> [String: Any] in
            var o: [String: Any] = [:]; if let a = c.acc { o["acc"] = ms(a) }; if let d = c.done { o["done"] = ms(d) }; return o
        }
        w["tests"] = s.tests.map { ["at": ms($0.at), "s": $0.s, "t": $0.t] as [String: Any] }
        S["wisdom"] = w
        S["sound"] = ["music": s.sound.music, "nature": s.sound.nature]
        S["mix"] = ["voice": Int((s.mix.voice * 100).rounded()), "music": Int((s.mix.music * 100).rounded()), "nature": Int((s.mix.nature * 100).rounded()), "bell": Int((s.mix.bell * 100).rounded())]
        S["voiceName"] = s.voiceName
        S["daily"] = out(s.daily)
        S["haptics"] = s.haptics
        S["iosLastStep"] = s.lastStep
        if let p = s.prefsAt { S["prefsAt"] = ms(p) } else { S.removeValue(forKey: "prefsAt") }
        if let r = s.resetAt { S["resetAt"] = ms(r) } else { S.removeValue(forKey: "resetAt") }
        var J = baseJ
        J["entries"] = s.journal.map { e -> [String: Any] in
            var o: [String: Any] = ["id": e.id, "at": ms(e.at), "mood": e.mood.map { $0 as Any } ?? NSNull(), "text": e.text]
            if let m = e.min { o["min"] = n(m) }
            return o
        }
        J["deleted"] = out(s.journalDeleted)
        return (S, J)
    }

    static func same(_ a: [String: Any], _ b: [String: Any]) -> Bool {
        let opt: JSONSerialization.WritingOptions = [.sortedKeys]
        guard let x = try? JSONSerialization.data(withJSONObject: a, options: opt),
              let y = try? JSONSerialization.data(withJSONObject: b, options: opt) else { return false }
        return x == y
    }
}

// MARK: - Keychain (session tokens)

enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.sumitwagh.sthira", kSecAttrAccount as String: key]
    }
    static func set(_ data: Data?, for key: String) {
        SecItemDelete(query(key) as CFDictionary)
        guard let data else { return }
        var q = query(key)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
    static func get(_ key: String) -> Data? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }
}

// MARK: - Account + sync client

struct AuthSession: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Double
    var userId: String
    var email: String
}

struct CloudError: Error {
    var code: String
    var status: Int
    var message: String

    /// Marathi message for the user.
    var text: String {
        switch code {
        case "network": return T("ac_err_net")
        case "invalid_credentials", "invalid_grant": return T("ac_err_cred")
        case "user_already_exists", "email_exists": return T("ac_err_exists")
        case "weak_password": return T("ac_err_weak")
        case "email_not_confirmed": return T("ac_err_confirm")
        case "over_email_send_rate_limit": return T("ac_err_rate")
        case "email_address_invalid", "validation_failed": return T("ac_err_email")
        default: return status == 429 ? T("ac_err_rate") : T("ac_err") + " " + message
        }
    }
}

@MainActor
@Observable
final class Cloud {
    static let base = "https://fibzdavatlvqdtzwhlhx.supabase.co"
    static let apiKey = "sb_publishable_mG3M1Y3ArJoCxCnbFIyQFQ_CKHKpksf"
    static let webURL = "https://sthira-dhyan.vercel.app"
    enum Status { case idle, busy, ok, failed }

    private(set) var session: AuthSession?
    private(set) var status: Status = .idle
    private(set) var lastSync: Date?
    var signedIn: Bool { session != nil }

    @ObservationIgnored weak var store: Store?
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var debounce: Task<Void, Never>?

    init() {
        if let d = Keychain.get("session") { session = try? JSONDecoder().decode(AuthSession.self, from: d) }
        let t = UserDefaults.standard.double(forKey: "sthira.lastSync")
        lastSync = t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    private func keep() {
        Keychain.set(session.flatMap { try? JSONEncoder().encode($0) }, for: "session")
        UserDefaults.standard.set(lastSync?.timeIntervalSince1970 ?? 0, forKey: "sthira.lastSync")
    }

    // MARK: HTTP

    @discardableResult
    private func call(_ path: String, method: String = "GET", body: Any? = nil, token: String? = nil, prefer: String? = nil) async throws -> Any? {
        var req = URLRequest(url: URL(string: Cloud.base + path)!)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue(Cloud.apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer " + (token ?? Cloud.apiKey), forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        if let body { req.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let data: Data, resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) }
        catch { throw CloudError(code: "network", status: 0, message: error.localizedDescription) }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = data.isEmpty ? nil : try? JSONSerialization.jsonObject(with: data)
        guard (200..<300).contains(status) else {
            let d = json as? [String: Any] ?? [:]
            let code = (d["error_code"] ?? d["code"] ?? d["error"]).map { "\($0)" } ?? ""
            let msg = (d["msg"] ?? d["message"] ?? d["error_description"]).map { "\($0)" } ?? "HTTP \(status)"
            throw CloudError(code: code, status: status, message: msg)
        }
        return json
    }

    private func adopt(_ any: Any?) -> Bool {
        guard let j = any as? [String: Any], let access = j["access_token"] as? String,
              let user = j["user"] as? [String: Any], let uid = user["id"] as? String else { return false }
        let exp = (j["expires_at"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970 + ((j["expires_in"] as? NSNumber)?.doubleValue ?? 3600)
        session = AuthSession(accessToken: access, refreshToken: j["refresh_token"] as? String ?? "", expiresAt: exp, userId: uid, email: user["email"] as? String ?? "")
        keep()
        return true
    }

    private func token() async throws -> String {
        guard let s = session else { throw CloudError(code: "signed_out", status: 0, message: "") }
        if s.expiresAt - 60 > Date().timeIntervalSince1970 { return s.accessToken }
        do {
            let j = try await call("/auth/v1/token?grant_type=refresh_token", method: "POST", body: ["refresh_token": s.refreshToken])
            _ = adopt(j)
            return session?.accessToken ?? s.accessToken
        } catch let e as CloudError {
            if e.status == 400 || e.status == 401 { session = nil; keep(); store?.flash(T("ac_expired")) }
            throw e
        }
    }

    // MARK: Auth

    enum SignUpResult { case signedIn, confirmEmail }

    func signIn(email: String, password: String) async throws {
        let j = try await call("/auth/v1/token?grant_type=password", method: "POST", body: ["email": email, "password": password])
        _ = adopt(j)
        await sync(loud: true)
    }

    func signUp(email: String, password: String) async throws -> SignUpResult {
        let redirect = Cloud.webURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? Cloud.webURL
        let j = try await call("/auth/v1/signup?redirect_to=\(redirect)", method: "POST", body: ["email": email, "password": password])
        if adopt(j) { await sync(loud: true); return .signedIn }
        if let d = j as? [String: Any], let ids = d["identities"] as? [Any], ids.isEmpty {
            throw CloudError(code: "user_already_exists", status: 422, message: "")
        }
        return .confirmEmail
    }

    func forgot(email: String) async throws {
        let redirect = Cloud.webURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? Cloud.webURL
        try await call("/auth/v1/recover?redirect_to=\(redirect)", method: "POST", body: ["email": email])
    }

    func signOut() {
        let tok = session?.accessToken
        session = nil; lastSync = nil; status = .idle
        keep()
        if let tok { Task { try? await self.call("/auth/v1/logout", method: "POST", token: tok) } }
    }

    // MARK: Sync

    func schedule() {
        guard signedIn else { return }
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    func sync(loud: Bool = false) async {
        guard let store, let s = session else { return }
        if busy { again = true; return }
        busy = true; status = .busy
        do {
            let tok = try await token()
            let rows = try await call("/rest/v1/sthira_sync?select=state,journal&user_id=eq.\(s.userId)", token: tok) as? [[String: Any]]
            let remoteS = rows?.first?["state"] as? [String: Any] ?? [:]
            let remoteJ = rows?.first?["journal"] as? [String: Any] ?? [:]
            var local = store.state
            local.prefsAt = store.editedAt
            let merged = remoteS.isEmpty ? local : SyncMerge.merge(local, WebDoc.fromWeb(remoteS, remoteJ))
            let changedHere = merged != local
            if changedHere { store.applyRemote(merged) }
            let out = WebDoc.toWeb(merged, baseS: remoteS, baseJ: remoteJ)
            if remoteS.isEmpty || !WebDoc.same(out.S, remoteS) || !WebDoc.same(out.J, remoteJ) {
                try await call("/rest/v1/sthira_sync?on_conflict=user_id", method: "POST",
                               body: ["user_id": s.userId, "state": out.S, "journal": out.J, "device": "ios"] as [String: Any],
                               token: tok, prefer: "resolution=merge-duplicates,return=minimal")
            }
            lastSync = Date(); status = .ok; keep()
            if loud { store.flash(T(changedHere ? "ac_welcome_back" : "ac_synced")) }
        } catch let e as CloudError {
            status = .failed
            if loud && e.code != "signed_out" { store.flash(e.code == "network" ? T("ac_err_net") : T("sync_err")) }
        } catch {
            status = .failed
        }
        busy = false
        if again { again = false; schedule() }
    }

    var statusLine: String {
        guard signedIn else { return "" }
        switch status {
        case .busy: return T("ac_syncing")
        case .failed: return T("ac_sync_failed")
        default:
            guard let d = lastSync else { return T("ac_never") }
            return T("ac_last") + " " + d.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(AppLang.locale))
        }
    }
}
