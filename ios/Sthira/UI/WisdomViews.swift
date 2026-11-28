import SwiftUI

struct WisdomView: View {
    @Environment(Store.self) private var store
    @State private var cat = ""
    @State private var src = ""
    @State private var query = ""
    @State private var testing = false

    var body: some View {
        let ws = store.wisdomStats
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = Content.wisdom.lessons.filter {
            (cat.isEmpty || $0.cat == cat) && (src.isEmpty || $0.src == src) &&
            (q.isEmpty || ($0.title + " " + $0.tr + " " + $0.ref + " " + ($0.verse ?? "")).lowercased().contains(q))
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(T("w_sub")).foregroundStyle(Color.muted)
                HStack(spacing: 24) {
                    StatTile(value: D("\(ws.read)/\(ws.total)"), label: T("p_w_read"))
                    StatTile(value: D(ws.streak), label: T("p_w_streak"))
                    StatTile(value: D(ws.chalDone), label: T("p_w_chal"))
                }
                DailyWisdomCard()
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(T("w_test")).font(.display(20))
                        Text(ws.read >= 3 ? T("w_test_sub") + (ws.bestScore.map { " · " + T("w_test_best", ["s": $0.s, "t": $0.t]) } ?? "") : T("w_test_need", ["n": ws.read]))
                            .font(.ui(13)).foregroundStyle(Color.muted)
                    }
                    Spacer()
                    Button(T("w_test_start")) { testing = true }.buttonStyle(PrimaryButton(small: true)).disabled(ws.read < 3).opacity(ws.read < 3 ? 0.45 : 1)
                }
                .padding(16).background(Color.sunk, in: RoundedRectangle(cornerRadius: 16))

                Eyebrow(text: T("w_cats"))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack { ForEach([""] + Content.catOrder, id: \.self) { c in Pill(text: c.isEmpty ? T("w_all") : (Content.wisdom.cats[c] ?? c), selected: cat == c) { cat = c } } }
                }
                Eyebrow(text: T("w_srcs"))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack { ForEach([""] + Content.srcOrder, id: \.self) { s in Pill(text: s.isEmpty ? T("w_all") : (Content.wisdom.srcs[s]?.name ?? s), selected: src == s) { src = s } } }
                }
                if !src.isEmpty, let about = Content.wisdom.srcs[src]?.about { Text(about).font(.ui(14)).foregroundStyle(Color.muted) }
                Text(T("w_count", ["n": list.count])).font(.ui(12)).foregroundStyle(Color.muted)
                if list.isEmpty { Text(T("w_empty")).foregroundStyle(Color.muted) }
                VStack(spacing: 0) { ForEach(list) { WisdomRow(lesson: $0) } }
                DisclosureGroup(T("w_about")) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Content.srcOrder, id: \.self) { s in
                            if let x = Content.wisdom.srcs[s] { VStack(alignment: .leading) { Text(x.name).font(.ui(16, .semibold)); Text(x.about).font(.ui(14)).foregroundStyle(Color.muted) } }
                        }
                        Text(T("w_about_note")).font(.ui(12)).foregroundStyle(Color.muted)
                        Text(T("w_note")).font(.ui(12)).foregroundStyle(Color.muted)
                    }.padding(.top, 8)
                }.tint(Color.sageDeep)
            }
            .padding(20)
        }
        .searchable(text: $query, prompt: T("w_search"))
        .screen()
        .navigationTitle(T("w_title"))
        .toolbar { AppToolbar() }
        .navigationDestination(for: WisdomLesson.self) { WisdomLessonView(lesson: $0) }
        .fullScreenCover(isPresented: $testing) { KnowledgeTestView() }
    }
}

struct WisdomRow: View {
    @Environment(Store.self) private var store
    let lesson: WisdomLesson
    var body: some View {
        let read = store.state.wisdomRead[lesson.id] != nil
        HStack(spacing: 12) {
            NavigationLink(value: lesson) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(read ? Color.sage : Color.kesarSoft)
                        Image(systemName: read ? "checkmark" : "flame").font(.system(size: 14, weight: .semibold)).foregroundStyle(read ? Color.onSage : Color.kesar)
                    }.frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lesson.title).font(.ui(17, .medium)).foregroundStyle(Color.ink)
                        HStack(spacing: 6) {
                            Chip(text: Content.wisdom.srcs[lesson.src]?.name ?? "", tint: .kesar, bg: .kesarSoft)
                            Chip(text: Content.wisdom.cats[lesson.cat] ?? "")
                        }
                    }
                    Spacer(minLength: 0)
                }
            }.buttonStyle(.plain)
            SaveButton(id: lesson.id)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
    }
}

struct WisdomLessonView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let lesson: WisdomLesson
    @State private var pick: Int?

    var body: some View {
        let x = lesson
        let read = store.state.wisdomRead[x.id] != nil
        let c = store.state.wisdomChal[x.id] ?? ChallengeRecord()
        let all = Content.wisdom.lessons
        let next = all[((all.firstIndex(of: x) ?? 0) + 1) % all.count]
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Flow {
                        Chip(text: Content.wisdom.srcs[x.src]?.name ?? "", tint: .kesar, bg: .kesarSoft)
                        Chip(text: Content.wisdom.cats[x.cat] ?? "")
                        if read { Chip(text: T("w_read_done"), tint: .sageDeep, bg: .sageSoft) }
                    }
                    Text(x.title).font(.display(30))
                }
                if let v = x.verse {
                    section(T("w_sec_verse"), tag: T("w_tag_source"), source: true) { VerseBlock(verse: v, ref: x.ref) }
                } else {
                    section(T("w_sec_story"), tag: T("w_tag_source"), source: true) {
                        Text(x.ref).font(.ui(13)).foregroundStyle(Color.muted)
                        if let n = x.storyNote { Text(n).font(.ui(13)).foregroundStyle(Color.muted) }
                    }
                }
                section(x.verse != nil ? T("w_sec_tr") : T("w_sec_story"), tag: T("w_tag_tr"), source: true) {
                    Text(x.tr).font(.display(19)).lineSpacing(6)
                }
                if let r = x.related {
                    section(T("w_sec_related"), tag: T("w_tag_source"), source: true) { VerseBlock(verse: r.verse, ref: r.ref, small: true); Text(r.tr) }
                }
                section(T("w_sec_explain")) { Text(x.explain).lineSpacing(4) }
                section(T("w_sec_modern"), tag: T("w_tag_modern")) { Text(x.modern).lineSpacing(4) }
                    .padding(16).background(Color.sageSoft, in: RoundedRectangle(cornerRadius: 16))
                section(T("w_sec_steps"), tag: T("w_tag_practice")) { numbered(x.steps) }
                section(T("w_sec_example"), tag: T("w_tag_modern")) {
                    Card(bg: .sunk, stroke: nil) { Text(x.example.title).font(.ui(17, .semibold)); Text(x.example.text) }
                }
                section(T("w_sec_benefits")) {
                    ForEach(x.benefits, id: \.self) { b in HStack(alignment: .firstTextBaseline) { Circle().fill(Color.kesar).frame(width: 6, height: 6); Text(b) } }
                }
                if let m = x.med {
                    section(T("w_sec_med")) {
                        Button { router.play(m.script, m.min) } label: { Label(T("w_listen_med", ["n": Int(m.min)]), systemImage: "play.fill") }.buttonStyle(SecondaryButton())
                    }
                }
                section(T("w_challenge_today"), tag: T("w_tag_practice")) {
                    Text(x.challenge)
                    if c.done != nil { Chip(text: "✓ " + T("w_chal_done"), tint: .sageDeep, bg: .sageSoft) }
                    else if c.acc != nil {
                        Button(T("w_mark_chal_done")) { store.state.wisdomChal[x.id] = ChallengeRecord(acc: c.acc, done: Date()); store.checkBadges() }.buttonStyle(PrimaryButton(small: true))
                    } else {
                        Button(T("w_accept")) { store.state.wisdomChal[x.id] = ChallengeRecord(acc: Date(), done: nil) }.buttonStyle(SecondaryButton(small: true))
                    }
                }
                .padding(16).overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.kesar, style: StrokeStyle(lineWidth: 1, dash: [5])))
                section(T("w_sec_quiz")) {
                    QuizBlock(quiz: x.quiz, pick: $pick, previouslyCorrect: store.state.wisdomQuiz.contains(x.id)) { ok in
                        if ok { if !store.state.wisdomQuiz.contains(x.id) { store.state.wisdomQuiz.append(x.id) }; store.markWisdomRead(x.id) }
                    }
                }
                Text(T("w_note")).font(.ui(12)).foregroundStyle(Color.muted)
                HStack {
                    if read { Chip(text: "✓ " + T("w_read_done"), tint: .sageDeep, bg: .sageSoft) }
                    else { Button { store.markWisdomRead(x.id) } label: { Label(T("w_mark_read"), systemImage: "checkmark") }.buttonStyle(PrimaryButton()) }
                    Spacer()
                    NavigationLink(value: next) { HStack { Text(T("w_next")); Image(systemName: "chevron.right") } }.buttonStyle(SecondaryButton())
                }
            }
            .padding(20)
        }
        .screen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { SaveButton(id: x.id) } }
        .onChange(of: lesson) { _, _ in pick = nil }
    }

    private func section<V: View>(_ title: String, tag: String? = nil, source: Bool = false, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) { Text(title).font(.display(21)); if let tag { Tag(text: tag, source: source) } }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct KnowledgeTestView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var qs: [WisdomLesson] = []
    @State private var i = 0
    @State private var picks: [Int?] = []
    @State private var done = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if qs.isEmpty { EmptyView() }
                    else if done { results }
                    else { question }
                }
                .padding(20)
            }
            .screen()
            .navigationTitle(T("w_test"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(T("w_test_exit")) { dismiss() } } }
        }
        .onAppear(perform: start)
    }

    private func start() {
        qs = Array(Content.wisdom.lessons.filter { store.state.wisdomRead[$0.id] != nil }.shuffled().prefix(5))
        picks = Array(repeating: nil, count: qs.count); i = 0; done = false
    }

    private var question: some View {
        let x = qs[i]
        let pk = picks[i]
        return VStack(alignment: .leading, spacing: 14) {
            Text(T("w_test_q", ["a": i + 1, "b": qs.count])).font(.ui(13, .semibold)).foregroundStyle(Color.muted)
            HStack(spacing: 4) { ForEach(0..<qs.count, id: \.self) { k in Capsule().fill(k == i ? Color.sage : k < i ? Color.sageSoft : Color.line).frame(height: 6) } }
            Text(x.quiz.q).font(.display(22))
            Chip(text: Content.wisdom.srcs[x.src]?.name ?? "", tint: .kesar, bg: .kesarSoft)
            ForEach(Array(x.quiz.opts.enumerated()), id: \.offset) { k, o in
                let col: Color? = pk == nil ? nil : (k == x.quiz.a ? .good : (k == pk ? .warn : nil))
                Button { if pk == nil { picks[i] = k } } label: {
                    Text(o).frame(maxWidth: .infinity, alignment: .leading).padding(14).foregroundStyle(Color.ink)
                        .background((col ?? .surface).opacity(col == nil ? 1 : 0.14), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(col ?? .line, lineWidth: col == nil ? 1 : 2))
                }.buttonStyle(.plain)
            }
            if pk != nil {
                Text(x.quiz.why).font(.ui(15)).padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Color.sunk, in: RoundedRectangle(cornerRadius: 14))
                Button(i < qs.count - 1 ? T("w_test_next") : T("w_test_finish")) {
                    if i < qs.count - 1 { i += 1 } else {
                        done = true
                        let s = zip(picks, qs).filter { $0.0 == $0.1.quiz.a }.count
                        store.state.tests.append(TestRecord(at: Date(), s: s, t: qs.count))
                        store.checkBadges()
                    }
                }.buttonStyle(PrimaryButton())
            }
        }
    }

    private var results: some View {
        let s = zip(picks, qs).filter { $0.0 == $0.1.quiz.a }.count
        return VStack(alignment: .leading, spacing: 16) {
            Text("\(D(s)) / \(D(qs.count))").font(.display(48)).foregroundStyle(Color.kesar)
            Text(T("w_test_score", ["s": s, "t": qs.count]))
            Button(T("w_test_again")) { start() }.buttonStyle(PrimaryButton())
            SectionTitle(text: T("w_test_review"))
            ForEach(Array(qs.enumerated()), id: \.offset) { k, x in
                let ok = picks[k] == x.quiz.a
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle").foregroundStyle(ok ? Color.good : Color.warn)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.quiz.q).font(.ui(16, .medium))
                        Text(x.quiz.opts[x.quiz.a]).font(.ui(14)).foregroundStyle(Color.muted)
                        Text(T("w_test_from", ["r": x.title])).font(.ui(12)).foregroundStyle(Color.faint)
                    }
                }
            }
        }
    }
}
