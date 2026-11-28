import Foundation

struct TimelineEvent: Hashable {
    enum Kind: Hashable { case voice, phase }
    var t: Double
    var kind: Kind
    var text: String = ""
    var phase: String = ""
    var dur: Double = 0
    var voiced = false
    var soft = false
}

struct Timeline {
    var events: [TimelineEvent]
    var total: Double
    var isPaced: Bool { events.contains { $0.kind == .phase } }
}

enum TimelineBuilder {
    /// Duration of a narration clip for the chosen voice (falls back to an estimate).
    static func clipDur(_ text: String, voice: String) -> Double {
        let key = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let c = Content.voices[voice]?[key] { return c.dur }
        return max(1.5, Double(text.count) / (AppLang.isEN ? 13 : 12))
    }

    static func build(_ key: String, minutes: Double, voice: String) -> Timeline {
        let sc = Content.script(key)
        let total = (minutes * 60).rounded()
        var ev: [TimelineEvent] = []
        func say(_ t: Double, _ text: String, soft: Bool = false) -> Double {
            ev.append(TimelineEvent(t: t, kind: .voice, text: text, soft: soft))
            return t + clipDur(text, voice: voice)
        }

        switch sc.kind {
        case "seq":
            var t = 2.0
            for x in sc.open ?? [] { t = say(t, x) + 2.5 }
            let closeLen = (sc.close ?? []).reduce(0) { $0 + clipDur($1, voice: voice) + 3 } + 4
            let parts = sc.parts ?? []
            let partsMin = parts.reduce(0) { $0 + $1.min }
            let scale = max(0.3, (total - t - closeLen) / max(1, partsMin * 60))
            for p in parts {
                let sub = build(p.script, minutes: p.min * scale, voice: voice)
                for e in sub.events { var c = e; c.t += t; ev.append(c) }
                t += sub.total
            }
            t += 1
            for x in sc.close ?? [] { t = say(t, x) + 3 }
            return Timeline(events: ev.sorted { $0.t < $1.t }, total: max(total, (t + 2).rounded(.up)))

        case "paced":
            var t = 1.5
            for x in sc.open ?? [] { t = say(t, x) + 2.2 }
            let closeLen = (sc.close ?? []).reduce(0) { $0 + clipDur($1, voice: voice) + 2.5 } + 3
            let cycle = sc.cycle ?? []
            let cyc = cycle.reduce(0) { $0 + $1.dur }
            let rounds = max(1, Int((total - t - closeLen) / max(cyc, 1)))
            let voiced = sc.voiced ?? 3, every = max(1, sc.every ?? 4)
            let remind = sc.remind ?? []
            var ri = 0
            for r in 0..<rounds {
                if r >= voiced, (r - voiced) % every == 0, !remind.isEmpty {
                    ev.append(TimelineEvent(t: t + 0.2, kind: .voice, text: remind[ri % remind.count], soft: true)); ri += 1
                }
                for c in cycle {
                    ev.append(TimelineEvent(t: t, kind: .phase, phase: c.phase, dur: c.dur, voiced: r < voiced))
                    if r < voiced, !c.text.isEmpty { ev.append(TimelineEvent(t: t + 0.05, kind: .voice, text: c.text)) }
                    t += c.dur
                }
            }
            t += 1
            for x in sc.close ?? [] { t = say(t, x) + 2.5 }
            return Timeline(events: ev.sorted { $0.t < $1.t }, total: max((t + 1).rounded(.up), (minutes * 60).rounded()))

        default: // flow
            var t = 3.0
            for x in sc.open ?? [] { t = say(t, x) + 5 }
            let close = sc.close ?? []
            let closeLen = close.reduce(0) { $0 + clipDur($1, voice: voice) + 6 } + 6
            let closeAt = total - closeLen
            let pool = sc.pool ?? []
            let midStart = t + 12, midEnd = closeAt - 10
            if midEnd > midStart, !pool.isEmpty {
                let span = midEnd - midStart
                let n: Int
                if sc.ordered == true { n = pool.count }
                else {
                    let gap = sc.sparse == true ? max(120, span / Double(pool.count)) : min(140, max(40, span / Double(pool.count)))
                    n = max(1, Int((span / gap).rounded()))
                }
                let step = span / Double(n)
                for i in 0..<n {
                    if sc.ordered == true, i >= pool.count { break }
                    _ = say(midStart + Double(i) * step, pool[i % pool.count])
                }
            }
            var tc = max(closeAt, t + 4)
            for x in close { tc = say(tc, x) + 6 }
            return Timeline(events: ev.sorted { $0.t < $1.t }, total: max(total, tc.rounded(.up)))
        }
    }
}
