import SwiftUI

struct TodayView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 12 ? T("greet_morning") : h < 17 ? T("greet_afternoon") : T("greet_evening")
    }

    private var prefScript: String { ["breath": "breath", "body": "body"][store.state.tech] ?? "breath" }

    var body: some View {
        let st = store.stats
        let nl = store.nextLesson
        let rec = nl?.guided ?? GuidedRef(script: prefScript, min: Double(store.state.planMin))
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLang.locale)))
                        .font(.ui(14, .semibold)).foregroundStyle(Color.muted)
                    Text(greeting + (store.state.name.isEmpty ? "" : ", " + store.state.name)).font(.display(32))
                    Text(T("today_sub")).foregroundStyle(Color.muted)
                }

                if let sug = store.planSuggestion {
                    Card(bg: .kesarSoft, stroke: .kesar) {
                        Text(T("plan_suggest_title")).font(.display(20))
                        Text(T("plan_suggest_body", ["a": sug.a, "b": sug.b])).font(.ui(15))
                        HStack {
                            Button(T("plan_accept", ["b": sug.b])) { store.state.planMin = sug.b; store.state.planSince = Date() }.buttonStyle(PrimaryButton(small: true))
                            Button(T("plan_stay", ["a": sug.a])) { store.state.planDismissed = Date(); store.state.planSince = Date() }.buttonStyle(SecondaryButton(small: true))
                        }
                    }
                }

                // Recommended session
                ZStack(alignment: .topTrailing) {
                    Orb().frame(width: 190, height: 190).offset(x: 50, y: -50).opacity(0.9)
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: T("today_rec"))
                        Text(Content.script(rec.script).name).font(.display(28))
                        HStack {
                            Chip(text: T("min_short", ["n": Int(rec.min)]), tint: .sageDeep, bg: .surface)
                            Chip(text: st.streak > 0 ? T("streak", ["n": st.streak]) : (store.state.sessions.isEmpty ? T("streak_0") : T("streak_paused")), bg: .surface)
                        }
                        Button { router.play(rec.script, rec.min, lesson: nl?.id) } label: {
                            Label(T("start_session", ["n": Int(rec.min)]), systemImage: "play.fill")
                        }.buttonStyle(PrimaryButton())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(20)
                .background(Color.sageSoft, in: RoundedRectangle(cornerRadius: 24))
                .clipShape(RoundedRectangle(cornerRadius: 24))

                // Continue learning
                if let nl {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(text: T("today_continue"), trailing: T("lessons_count", ["d": st.lessonsDone, "t": Content.course.lessons.count]))
                        NavigationLink(value: nl) {
                            HStack(spacing: 14) {
                                LessonBadge(state: .next, label: D(nl.id))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(T("level", ["n": nl.lvl]) + " · " + Content.course.levels[nl.lvl - 1].name).font(.ui(13)).foregroundStyle(Color.muted)
                                    Text(nl.title).font(.ui(17, .semibold)).foregroundStyle(Color.ink)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Color.faint)
                            }
                            .padding(14).background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Card { Text(T("all_done")) }
                }

                // Daily practice challenge
                let ch = nl ?? Content.course.lessons.last!
                let done = store.state.daily[Store.dayKey(Date())] != nil
                Card(bg: .bg, stroke: .sage) {
                    HStack { Eyebrow(text: T("daily_chal")); Spacer(); Text(T("lesson_n", ["n": ch.id])).font(.ui(12)).foregroundStyle(Color.muted) }
                    Text(ch.daily)
                    if done {
                        Chip(text: "✓ " + T("chal_done"), tint: .sageDeep, bg: .sageSoft)
                    } else {
                        Button(T("chal_mark")) {
                            store.state.daily[Store.dayKey(Date())] = Date()
                            store.checkBadges(); store.flash(T("chal_toast"))
                        }.buttonStyle(PrimaryButton(small: true))
                    }
                }

                DailyWisdomCard(compact: true)

                WeekSummary()

                // Quick start
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(text: T("today_quick"))
                    Text(T("today_quick_sub")).font(.ui(14)).foregroundStyle(Color.muted)
                    Flow {
                        ForEach([5, 10, 15, 20], id: \.self) { n in
                            Pill(text: T("min_short", ["n": n]), selected: false) { router.play("breath", Double(n)) }
                        }
                    }
                }
            }
            .padding(20)
        }
        .screen()
        .navigationTitle(T("app"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { AppToolbar() }
        .navigationDestination(for: Lesson.self) { LessonView(lesson: $0) }
        .navigationDestination(for: WisdomLesson.self) { WisdomLessonView(lesson: $0) }
    }
}

struct WeekSummary: View {
    @Environment(Store.self) private var store
    var body: some View {
        let st = store.stats
        let prevStart = Store.cal.date(byAdding: .day, value: -7, to: st.weekStart)!
        let pm = Int(store.state.sessions.filter { $0.at >= prevStart && $0.at < st.weekStart }.reduce(0) { $0 + $1.min }.rounded())
        let lessonsWk = store.state.lessons.values.filter { $0.done && ($0.at ?? .distantPast) >= st.weekStart }.count
        let chal = store.state.daily.values.filter { $0 >= st.weekStart }.count
        let msg = st.weekMin == 0 ? T("ws_msg_0") : st.weekMin >= pm ? T("ws_msg_up") : T("ws_msg_steady")
        let labels = AppLang.isEN ? ["M", "T", "W", "T", "F", "S", "S"] : ["सो", "मं", "बु", "गु", "शु", "श", "र"]
        let todayIdx = (Calendar.current.component(.weekday, from: Date()) + 5) % 7
        Card(bg: .sunk, stroke: nil) {
            HStack { Text(T("ws_title")).font(.display(20)); Spacer(); Text(T("ws_vs", ["m": pm])).font(.ui(12)).foregroundStyle(Color.muted) }
            HStack(spacing: 20) {
                StatTile(value: D(st.weekMin), label: T("ws_min"))
                StatTile(value: D(st.weekDays), label: T("ws_days"))
                StatTile(value: D(lessonsWk), label: T("ws_lessons"))
                StatTile(value: D(chal), label: T("ws_chal"))
            }
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { i in
                    let k = Store.dayKey(Store.cal.date(byAdding: .day, value: i, to: st.weekStart)!)
                    VStack(spacing: 4) {
                        Circle().fill(st.days.contains(k) ? Color.sage : Color.clear)
                            .overlay(Circle().stroke(i == todayIdx ? Color.sage : Color.line, lineWidth: 1.5))
                            .frame(width: 26, height: 26)
                        Text(labels[i]).font(.ui(11)).foregroundStyle(Color.faint)
                    }
                }
            }
            Text(msg).font(.ui(15))
        }
    }
}

struct DailyWisdomCard: View {
    @Environment(Store.self) private var store
    var compact = false
    var body: some View {
        let x = store.dailyWisdom
        let c = store.state.wisdomChal[x.id] ?? ChallengeRecord()
        Card {
            HStack { Eyebrow(text: T("w_daily")); Spacer(); Chip(text: Content.wisdom.srcs[x.src]?.name ?? "", tint: .kesar, bg: .kesarSoft) }
            if let v = x.verse {
                VerseBlock(verse: compact ? v.split(separator: "\n").prefix(2).joined(separator: "\n") : v, ref: x.ref, small: true)
            } else {
                Text(x.title).font(.display(20))
            }
            Text(x.tr).font(.ui(16))
            Divider()
            HStack { Eyebrow(text: T("w_challenge_today")); Tag(text: T("w_tag_practice")) }
            Text(x.challenge)
            HStack {
                if c.done != nil {
                    Chip(text: "✓ " + T("w_chal_done"), tint: .sageDeep, bg: .sageSoft)
                } else if c.acc != nil {
                    Button(T("w_mark_chal_done")) { store.state.wisdomChal[x.id] = ChallengeRecord(acc: c.acc, done: Date()); store.checkBadges() }
                        .buttonStyle(PrimaryButton(small: true))
                } else {
                    Button(T("w_accept")) { store.state.wisdomChal[x.id] = ChallengeRecord(acc: Date(), done: nil) }
                        .buttonStyle(PrimaryButton(small: true))
                }
                NavigationLink(T("w_read_full"), value: x).font(.ui(15, .medium))
            }
        }
    }
}
