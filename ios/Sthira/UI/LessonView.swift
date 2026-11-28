import SwiftUI

struct LessonView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    let lesson: Lesson

    static let sections = ["intro", "obj", "concept", "example", "demo", "steps", "guided", "tips", "mistakes", "practice", "quiz", "complete"]
    @State private var step = 0
    @State private var pick: Int?
    @State private var narrating = false
    @State private var showJournal = false

    var body: some View {
        let rec = store.state.lessons[lesson.id] ?? LessonRecord()
        let sec = LessonView.sections[step]
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(T("level", ["n": lesson.lvl]) + " · " + Content.course.levels[lesson.lvl - 1].name + " · " + T("lesson_n", ["n": lesson.id]))
                                .font(.ui(13, .semibold)).foregroundStyle(Color.muted)
                            Text(lesson.title).font(.display(30))
                            HStack(spacing: 4) {
                                ForEach(0..<LessonView.sections.count, id: \.self) { k in
                                    Capsule().fill(k == step ? Color.sage : (k < step || rec.done) ? Color.sageSoft : Color.line)
                                        .frame(height: 6)
                                        .onTapGesture { go(k) }
                                }
                            }
                        }
                        .id("top")
                        Text(T("step_of", ["a": step + 1, "b": LessonView.sections.count])).font(.ui(13, .semibold)).foregroundStyle(Color.muted)
                        Text(T("sec_" + sec)).font(.display(24))
                        content(sec, rec: rec)
                    }
                    .padding(20)
                }
                .onChange(of: step) { _, _ in withAnimation { proxy.scrollTo("top", anchor: .top) } }
            }
            HStack {
                Button { go(step - 1) } label: { Label(T("back"), systemImage: "chevron.left") }
                    .buttonStyle(SecondaryButton()).disabled(step == 0).opacity(step == 0 ? 0.4 : 1)
                Spacer()
                if step < LessonView.sections.count - 1 {
                    Button { go(step + 1) } label: { HStack { Text(T("next")); Image(systemName: "chevron.right") } }.buttonStyle(PrimaryButton())
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(Color.bg)
            .overlay(alignment: .top) { Rectangle().fill(Color.line).frame(height: 1) }
        }
        .screen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { SaveButton(id: lesson.id) } }
        .onAppear { step = min(store.state.lastStep[lesson.id] ?? 0, LessonView.sections.count - 1) }
        .onDisappear { stopNarration() }
        .sheet(isPresented: $showJournal) { NavigationStack { JournalComposer(prefill: lesson.reflect + "\n") } }
    }

    private func go(_ k: Int) {
        guard k >= 0, k < LessonView.sections.count else { return }
        stopNarration()
        step = k
        if LessonView.sections[k] != "quiz" { pick = nil }
        if !(store.state.lessons[lesson.id]?.done ?? false) { store.state.lastStep[lesson.id] = k }
    }

    private func stopNarration() { if narrating { AudioEngine.shared.stopVoice(); narrating = false } }

    @ViewBuilder
    private func content(_ sec: String, rec: LessonRecord) -> some View {
        switch sec {
        case "intro":
            HStack(spacing: 14) {
                Orb().frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 6) {
                    Eyebrow(text: T("teacher_says"))
                    if AudioEngine.shared.canNarrate(lesson.intro, voice: store.state.voiceName) {
                        Button {
                            if narrating { stopNarration() } else {
                                narrating = true
                                AudioEngine.shared.say(lesson.intro, voice: store.state.voiceName) { narrating = false }
                            }
                        } label: { Label(narrating ? T("narr_stop") : T("narr_play"), systemImage: narrating ? "pause.fill" : "play.fill") }
                            .buttonStyle(PrimaryButton(small: true))
                    }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.sageSoft, in: RoundedRectangle(cornerRadius: 16))
            Text(lesson.intro).font(.display(19)).lineSpacing(6)
            if let s = lesson.source {
                HStack { Eyebrow(text: T("w_sec_verse")); Tag(text: T("w_tag_source"), source: true) }
                VerseBlock(verse: s.verse, ref: s.ref, small: true)
                Text(s.tr)
            }
            if let safety = lesson.safety { SafetyBox(items: safety) }
        case "obj":
            bullets(lesson.objectives)
        case "concept":
            ForEach(lesson.concept, id: \.self) { Text($0).lineSpacing(4) }
            if let wid = lesson.wisdom, let w = Content.wisdomLesson(wid) {
                NavigationLink(value: w) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(T("w_linked") + " · " + (Content.wisdom.srcs[w.src]?.name ?? "")).font(.ui(13, .semibold)).foregroundStyle(Color.muted)
                        if let v = w.verse { Text(v.split(separator: "\n").first.map(String.init) ?? "").font(.sanskrit(18)).foregroundStyle(Color.ink) }
                        Text(w.title).font(.ui(15)).foregroundStyle(Color.ink)
                        Text(T("w_open") + " →").font(.ui(14, .medium)).foregroundStyle(Color.sageDeep)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.paper, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line))
                }.buttonStyle(.plain)
            }
        case "example":
            Card(bg: .sunk, stroke: nil) {
                Text(lesson.example.title).font(.ui(17, .semibold))
                Text(lesson.example.text)
            }
            Text(T("example_note")).font(.ui(12)).foregroundStyle(Color.muted)
        case "demo":
            Eyebrow(text: T("demo_label"))
            DemoView(kind: lesson.demo)
            Text(T("demo_" + lesson.demo)).font(.ui(14)).foregroundStyle(Color.muted)
        case "steps":
            numbered(lesson.steps)
            if let safety = lesson.safety { SafetyBox(items: safety) }
        case "guided":
            let tl = TimelineBuilder.build(lesson.guided.script, minutes: lesson.guided.min, voice: store.state.voiceName)
            VStack(alignment: .leading, spacing: 12) {
                Eyebrow(text: T("guided_len", ["n": Int((tl.total / 60).rounded())]))
                Text(Content.script(lesson.guided.script).name).font(.display(26))
                Button { router.play(lesson.guided.script, lesson.guided.min, lesson: lesson.id) } label: {
                    Label(T("play_guided"), systemImage: "play.fill")
                }.buttonStyle(PrimaryButton())
                Text(T("guided_audio_note")).font(.ui(13)).foregroundStyle(Color.muted)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.sageSoft, in: RoundedRectangle(cornerRadius: 20))
            DisclosureGroup(T("transcript")) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(tl.events.filter { $0.kind == .voice }.enumerated()), id: \.offset) { _, e in
                        Text(clock(e.t) + " · " + e.text).font(.ui(14)).foregroundStyle(Color.muted)
                    }
                }.padding(.top, 8)
            }.tint(Color.sageDeep)
        case "tips":
            bullets(lesson.tips)
        case "mistakes":
            ForEach(lesson.mistakes, id: \.self) { m in
                VStack(alignment: .leading, spacing: 6) {
                    Label(m.m, systemImage: "xmark").foregroundStyle(Color.warn).font(.ui(16, .medium))
                    Label(m.f, systemImage: "checkmark").foregroundStyle(Color.ink)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line))
            }
        case "practice":
            Card { Eyebrow(text: T("daily_rec")); Text(lesson.daily) }
            Eyebrow(text: T("assignment"))
            Text(lesson.assignment)
            Toggle(T("ex_did"), isOn: Binding(
                get: { store.state.lessons[lesson.id]?.ex ?? false },
                set: { var r = store.state.lessons[lesson.id] ?? LessonRecord(); r.ex = $0; store.state.lessons[lesson.id] = r }
            ))
            Card {
                Eyebrow(text: T("reflect"))
                Text(lesson.reflect)
                Button { showJournal = true } label: { Label(T("reflect_write"), systemImage: "pencil") }.buttonStyle(SecondaryButton(small: true))
            }
        case "quiz":
            QuizBlock(quiz: lesson.quiz, pick: $pick, previouslyCorrect: rec.quiz) { correct in
                if correct { var r = store.state.lessons[lesson.id] ?? LessonRecord(); r.quiz = true; store.state.lessons[lesson.id] = r }
            }
        default:
            completeSection(rec)
        }
    }

    @ViewBuilder
    private func completeSection(_ rec: LessonRecord) -> some View {
        let all = Content.course.lessons
        let i = all.firstIndex(of: lesson) ?? 0
        if rec.done {
            Orb().frame(width: 110, height: 110)
            Text(T("lesson_done_title")).font(.display(26))
            Text(T("lesson_done_body")).foregroundStyle(Color.muted)
            if store.levelDone(lesson.lvl) {
                Card(bg: .kesarSoft, stroke: .kesar) {
                    Text(T("lvl_done_title", ["n": lesson.lvl])).font(.ui(17, .semibold))
                    Text(T("lvl_done_body")).font(.ui(15))
                }
            }
            if i + 1 < all.count {
                NavigationLink(value: all[i + 1]) { Text(T("next_lesson")) }.buttonStyle(PrimaryButton())
            }
        } else {
            if !rec.quiz { Text(T("need_quiz")).foregroundStyle(Color.muted) }
            HStack {
                Button { store.completeLesson(lesson.id) } label: { Label(T("mark_complete"), systemImage: "checkmark") }
                    .buttonStyle(PrimaryButton()).disabled(!rec.quiz).opacity(rec.quiz ? 1 : 0.45)
                if !rec.quiz { Button(T("sec_quiz")) { go(LessonView.sections.firstIndex(of: "quiz")!) }.buttonStyle(SecondaryButton()) }
            }
        }
    }

    private func bullets(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(items, id: \.self) { s in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle().fill(Color.kesar).frame(width: 6, height: 6)
                    Text(s)
                }
            }
        }
    }
}

func numbered(_ items: [String]) -> some View {
    VStack(alignment: .leading, spacing: 12) {
        ForEach(Array(items.enumerated()), id: \.offset) { i, s in
            HStack(alignment: .top, spacing: 12) {
                Text(D(i + 1)).font(.ui(14, .semibold)).foregroundStyle(Color.sageDeep)
                    .frame(width: 30, height: 30).background(Color.sageSoft, in: Circle())
                Text(s).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct QuizBlock: View {
    let quiz: Quiz
    @Binding var pick: Int?
    var previouslyCorrect = false
    var onAnswer: (Bool) -> Void

    var body: some View {
        let answered = pick != nil
        let right = pick == quiz.a
        VStack(alignment: .leading, spacing: 10) {
            Text(quiz.q).font(.display(20))
            ForEach(Array(quiz.opts.enumerated()), id: \.offset) { k, o in
                let state: Color? = answered && k == pick ? (right ? .good : .warn) : (!answered && previouslyCorrect && k == quiz.a ? .good : nil)
                Button {
                    pick = k
                    onAnswer(k == quiz.a)
                    UINotificationFeedbackGenerator().notificationOccurred(k == quiz.a ? .success : .warning)
                } label: {
                    Text(o).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                        .foregroundStyle(Color.ink)
                        .background((state ?? Color.surface).opacity(state == nil ? 1 : 0.14), in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(state ?? Color.line, lineWidth: state == nil ? 1 : 2))
                }.buttonStyle(.plain)
            }
            if answered {
                (Text(right ? T("quiz_correct") : T("quiz_wrong")).bold() + Text(right ? " " + quiz.why : ""))
                    .font(.ui(15)).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.sunk, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }
}
