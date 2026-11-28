import SwiftUI

struct ProgressScreen: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let st = store.stats
        let ws = store.wisdomStats
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text(T("week_summary", ["d": st.weekDays, "m": st.weekMin])).foregroundStyle(Color.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), alignment: .leading)], alignment: .leading, spacing: 16) {
                    StatTile(value: D(st.total), label: T("p_total_min"))
                    StatTile(value: D(st.count), label: T("p_sessions"))
                    StatTile(value: D(st.streak), label: T("p_streak"))
                    StatTile(value: D("\(st.lessonsDone)/\(Content.course.lessons.count)"), label: T("p_lessons"))
                    StatTile(value: D(st.xp), label: T("p_xp"))
                }

                last7
                heatmap

                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: T("p_month"))
                    Text(D(st.monthDays) + " / " + D(store.state.weekly * 4) + " " + T("p_days")).font(.display(24))
                    Meter(value: Double(st.monthDays) / Double(max(1, store.state.weekly * 4)))
                }

                moods

                Button { router.showJournal = true } label: { Label(T("journal_title"), systemImage: "book.closed") }.buttonStyle(SecondaryButton())

                // Wisdom progress
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(text: T("p_wisdom"))
                    HStack(spacing: 22) {
                        StatTile(value: D("\(ws.read)/\(ws.total)"), label: T("p_w_read"))
                        StatTile(value: D(ws.streak), label: T("p_w_streak"))
                        StatTile(value: D(ws.chalDone), label: T("p_w_chal"))
                        StatTile(value: ws.bestScore.map { D("\($0.s)/\($0.t)") } ?? "—", label: T("p_w_best"))
                    }
                    Eyebrow(text: T("p_w_cats"))
                    ForEach(Content.catOrder, id: \.self) { c in
                        progressRow(Content.wisdom.cats[c] ?? c, Content.wisdom.lessons.filter { $0.cat == c })
                    }
                    Eyebrow(text: T("p_w_srcs"))
                    ForEach(Content.srcOrder, id: \.self) { s in
                        progressRow(Content.wisdom.srcs[s]?.name ?? s, Content.wisdom.lessons.filter { $0.src == s })
                    }
                }

                // Journey
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(text: T("p_journey"))
                    ForEach(Content.course.levels) { lv in
                        let ls = Content.lessons(level: lv.n)
                        let d = ls.filter { store.isDone($0) }.count
                        let open = store.lessonState(ls[0]) != .locked
                        HStack(alignment: .top, spacing: 12) {
                            ZStack { Circle().fill(open ? Color.sage : Color.sunk); Text(D(lv.n)).font(.display(18)).foregroundStyle(open ? Color.onSage : Color.faint) }.frame(width: 40, height: 40)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(lv.name).font(.ui(17, .semibold))
                                Text(lv.sub + " · " + T("lessons_count", ["d": d, "t": ls.count])).font(.ui(12)).foregroundStyle(Color.muted)
                                Meter(value: Double(d) / Double(ls.count)).frame(maxWidth: 240)
                            }
                        }
                    }
                }

                // Rewards
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: T("rw_title"))
                    Text(T("rw_sub")).font(.ui(14)).foregroundStyle(Color.muted)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 12) {
                        ForEach(["bansuri", "waterfall", "ocean", "nad"], id: \.self) { k in
                            let ok = store.unlocked(k)
                            badgeCard(symbol: ok ? "music.note" : "lock", title: T((SoundPicker.music.contains(k) ? "mu_" : "na_") + k), sub: store.rewardHint(k), on: ok)
                        }
                    }
                }

                // Badges
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: T("p_badges"))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 12) {
                        ForEach(Store.badges) { b in
                            badgeCard(symbol: b.symbol, title: T("b_" + b.id), sub: T("b_\(b.id)_d"), on: store.state.badges[b.id] != nil)
                        }
                    }
                }

                // Certificates
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: T("cert_title"))
                    let done = Content.course.levels.filter { store.levelDone($0.n) }
                    if done.isEmpty { Text(T("cert_locked2")).font(.ui(14)).foregroundStyle(Color.muted) }
                    ForEach(done) { lv in
                        let cert = Certificate(level: lv, name: store.state.name, date: Content.lessons(level: lv.n).compactMap { store.state.lessons[$0.id]?.at }.max() ?? Date())
                        cert
                        if let img = ImageRenderer(content: cert.frame(width: 800, height: 520)).uiImage {
                            ShareLink(item: Image(uiImage: img), preview: SharePreview(T("cert_title"), image: Image(uiImage: img))) {
                                Label(T("cert_save"), systemImage: "square.and.arrow.up")
                            }.buttonStyle(SecondaryButton(small: true))
                        }
                    }
                }
            }
            .padding(20)
        }
        .screen()
        .navigationTitle(T("progress_title"))
        .toolbar { AppToolbar() }
    }

    private var last7: some View {
        let cal = Store.cal
        let today = cal.startOfDay(for: Date())
        let days: [(Date, Int)] = (0..<7).map { i in
            let d = cal.date(byAdding: .day, value: i - 6, to: today)!
            let m = store.state.sessions.filter { cal.isDate($0.at, inSameDayAs: d) }.reduce(0) { $0 + $1.min }
            return (d, Int(m.rounded()))
        }
        let maxV = max(10, days.map(\.1).max() ?? 0)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: T("p_last7"), trailing: T("min"))
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(0..<days.count, id: \.self) { i in
                    let d = days[i].0
                    let m = days[i].1
                    VStack(spacing: 6) {
                        Text(m > 0 ? D(m) : " ").font(.ui(11)).foregroundStyle(Color.muted)
                        RoundedRectangle(cornerRadius: 5).fill(m > 0 ? Color.sage : Color.line)
                            .frame(height: max(3, CGFloat(m) / CGFloat(maxV) * 110))
                        Text(d.formatted(.dateTime.weekday(.narrow).locale(Locale(identifier: "mr_IN")))).font(.ui(11)).foregroundStyle(Color.faint)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 150, alignment: .bottom)
        }
    }

    private var heatmap: some View {
        let cal = Store.cal
        let start = cal.date(byAdding: .day, value: -77, to: Store.startOfWeek())!
        var byDay: [String: Double] = [:]
        for s in store.state.sessions { byDay[Store.dayKey(s.at), default: 0] += s.min }
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: T("p_weeks"))
            HStack(spacing: 4) {
                ForEach(0..<12, id: \.self) { w in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { d in
                            let day = cal.date(byAdding: .day, value: w * 7 + d, to: start)!
                            let v = byDay[Store.dayKey(day)] ?? 0
                            RoundedRectangle(cornerRadius: 3)
                                .fill(day > Date() ? Color.clear : v >= 20 ? Color.sage : v >= 10 ? Color.sage.opacity(0.7) : v > 0 ? Color.sage.opacity(0.4) : Color.sunk)
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
        }
    }

    private var moods: some View {
        let ms = store.state.journal.filter { $0.mood != nil }.sorted { $0.at < $1.at }.suffix(21)
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: T("p_mood"))
            if ms.isEmpty { Text(T("p_no_mood")).font(.ui(14)).foregroundStyle(Color.muted) }
            else {
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(Array(ms)) { e in RoundedRectangle(cornerRadius: 4).fill(Color.kesar.opacity(0.8)).frame(width: 14, height: CGFloat(e.mood ?? 0) * 16) }
                }.frame(height: 84, alignment: .bottom)
            }
            Text(T("p_mood_note")).font(.ui(12)).foregroundStyle(Color.muted)
        }
    }

    private func progressRow(_ label: String, _ items: [WisdomLesson]) -> some View {
        let d = items.filter { store.state.wisdomRead[$0.id] != nil }.count
        return VStack(alignment: .leading, spacing: 3) {
            HStack { Text(label).font(.ui(14)); Spacer(); Text(D("\(d)/\(items.count)")).font(.ui(13)).foregroundStyle(Color.muted) }
            Meter(value: items.isEmpty ? 0 : Double(d) / Double(items.count), tint: .kesar)
        }
    }

    private func badgeCard(symbol: String, title: String, sub: String, on: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(on ? Color.kesar : Color.faint)
                .frame(width: 38, height: 38).background(on ? Color.kesarSoft : Color.sunk, in: Circle())
            Text(title).font(.ui(15, .semibold))
            Text(sub).font(.ui(12)).foregroundStyle(Color.muted)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(on ? Color.surface : Color.clear, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line, style: StrokeStyle(lineWidth: 1, dash: on ? [] : [4])))
    }
}

struct Certificate: View {
    let level: Level
    let name: String
    let date: Date
    var body: some View {
        ZStack {
            Color(red: 0.984, green: 0.973, blue: 0.945)
            RoundedRectangle(cornerRadius: 4).stroke(Color(red: 0.337, green: 0.431, blue: 0.318), lineWidth: 2).padding(14)
            VStack(spacing: 10) {
                Circle().fill(Color(red: 0.337, green: 0.431, blue: 0.318)).frame(width: 26, height: 26)
                    .padding(14).background(Circle().fill(Color(red: 0.867, green: 0.894, blue: 0.827)))
                Text(T("app") + " · " + T("cert_title")).font(.display(16)).foregroundStyle(.gray)
                Text(name.isEmpty ? "—" : name).font(.display(32)).foregroundStyle(Color(red: 0.157, green: 0.188, blue: 0.145))
                Text(T("cert_line")).font(.ui(14)).foregroundStyle(.gray)
                Text(T("level", ["n": level.n]) + " · " + level.name).font(.display(22)).foregroundStyle(Color(red: 0.227, green: 0.302, blue: 0.208))
                Text(date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "mr_IN")))).font(.ui(13)).foregroundStyle(.gray)
            }
            .padding(30)
        }
        .aspectRatio(800.0 / 520.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
