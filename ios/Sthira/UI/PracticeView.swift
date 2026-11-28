import SwiftUI

struct PracticeView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var timerMin = 10
    @State private var interval = 0
    @State private var silent = false
    @State private var previewing = false

    static let groups: [(String, [String])] = [
        ("pg_med", ["settle", "breath", "count", "thoughts", "mindful", "witness", "dharana", "mantra", "maitri"]),
        ("pg_breath", ["deep", "anulom", "bhramari", "routine"]),
        ("pg_relax", ["body", "nidra"]),
        ("pg_trad", ["pratyahara", "gita", "inquiry", "ocean", "silence", "sadhana"])
    ]
    static let mins: [String: [Int]] = ["deep": [5, 10], "anulom": [5, 10], "bhramari": [5], "routine": [15], "sadhana": [30, 45], "nidra": [20, 30], "silence": [30, 45], "body": [10, 20], "posture": [5]]

    private func unlockLesson(_ key: String) -> Lesson? {
        guard let l = Content.course.lessons.first(where: { $0.guided.script == key }) else { return nil }
        return store.lessonState(l) == .locked ? l : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(text: T("guided_title"))
                    Text(T("guided_sub2")).font(.ui(14)).foregroundStyle(Color.muted)
                    ForEach(0..<PracticeView.groups.count, id: \.self) { gi in
                        let g = PracticeView.groups[gi]
                        Eyebrow(text: T(g.0)).padding(.top, 8)
                        VStack(spacing: 0) {
                            ForEach(g.1, id: \.self) { k in
                                let locked = unlockLesson(k)
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Content.script(k).name).font(.ui(17, .medium))
                                        if let l = locked { Text(T("unlock_by_lesson", ["n": l.id])).font(.ui(12)).foregroundStyle(Color.muted) }
                                    }
                                    Spacer()
                                    if locked != nil {
                                        Image(systemName: "lock.fill").foregroundStyle(Color.faint)
                                    } else {
                                        HStack(spacing: 6) {
                                            ForEach(PracticeView.mins[k] ?? [5, 10, 15, 20], id: \.self) { n in
                                                Button(D(n)) { router.play(k, Double(n)) }
                                                    .font(.ui(15, .medium)).frame(minWidth: 40, minHeight: 36)
                                                    .background(Color.surface, in: Capsule()).overlay(Capsule().stroke(Color.line))
                                                    .buttonStyle(.plain)
                                                    .accessibilityLabel(T("min_short", ["n": n]))
                                            }
                                        }
                                    }
                                }
                                .padding(.vertical, 10)
                                .overlay(alignment: .bottom) { Rectangle().fill(Color.line).frame(height: 1) }
                                .opacity(locked == nil ? 1 : 0.55)
                            }
                        }
                    }
                    Text(T("min")).font(.ui(12)).foregroundStyle(Color.muted)
                }

                Card {
                    Text(T("snd_title")).font(.display(22))
                    Text(T("snd_sub")).font(.ui(14)).foregroundStyle(Color.muted)
                    SoundPicker()
                    HStack {
                        Button {
                            previewing.toggle()
                            if previewing { AudioEngine.shared.activate(); AudioEngine.shared.mix = store.state.mix; AudioEngine.shared.startMusic(store.state.sound.music); AudioEngine.shared.startNature(store.state.sound.nature) }
                            else { AudioEngine.shared.stopBeds() }
                        } label: { Label(previewing ? T("snd_stop") : T("snd_preview"), systemImage: previewing ? "stop.fill" : "play.fill") }
                            .buttonStyle(SecondaryButton(small: true))
                    }
                }

                Card {
                    Text(T("timer_title")).font(.display(22))
                    Text(T("timer_sub")).font(.ui(14)).foregroundStyle(Color.muted)
                    Eyebrow(text: T("t_duration"))
                    Flow { ForEach(Store.durations, id: \.self) { n in Pill(text: T("min_short", ["n": n]), selected: timerMin == n) { timerMin = n } } }
                    Stepper(T("t_custom") + ": " + T("min_short", ["n": timerMin]), value: $timerMin, in: 1...120)
                    Eyebrow(text: T("t_interval"))
                    Flow { ForEach([0, 1, 2, 5, 10], id: \.self) { n in Pill(text: n == 0 ? T("t_off") : T("t_every", ["n": n]), selected: interval == n, locked: silent) { interval = n } } }
                    Toggle(isOn: $silent) {
                        VStack(alignment: .leading) { Text(T("t_silent")).font(.ui(16, .semibold)); Text(T("t_silent_d")).font(.ui(13)).foregroundStyle(Color.muted) }
                    }
                    Text(T("t_sound_from")).font(.ui(12)).foregroundStyle(Color.muted)
                    Button { stopPreview(); router.timer = TimerRequest(minutes: timerMin, intervalMin: silent ? 0 : interval, silent: silent) } label: {
                        Label(T("t_start"), systemImage: "play.fill").frame(maxWidth: .infinity)
                    }.buttonStyle(PrimaryButton())
                }
            }
            .padding(20)
        }
        .screen()
        .navigationTitle(T("nav_practice"))
        .toolbar { AppToolbar() }
        .onDisappear(perform: stopPreview)
        .onChange(of: router.guided) { _, v in if v != nil { stopPreview() } }
    }

    private func stopPreview() { if previewing { previewing = false; AudioEngine.shared.stopBeds() } }
}

struct SoundPicker: View {
    @Environment(Store.self) private var store
    var live = false
    static let music = ["none", "tanpura", "bansuri", "nad"]
    static let nature = ["none", "rain", "river", "waterfall", "ocean", "birds", "forest"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: T("snd_music"))
            Flow {
                ForEach(SoundPicker.music, id: \.self) { k in
                    Pill(text: T("mu_" + k), selected: store.state.sound.music == k, locked: !store.unlocked(k)) {
                        store.state.sound.music = k
                        if live || AudioEngine.shared.musicKind != "none" { AudioEngine.shared.startMusic(k) }
                    }
                }
            }
            Eyebrow(text: T("snd_nature"))
            Flow {
                ForEach(SoundPicker.nature, id: \.self) { k in
                    Pill(text: T("na_" + k), selected: store.state.sound.nature == k, locked: !store.unlocked(k)) {
                        store.state.sound.nature = k
                        if live || AudioEngine.shared.natureKind != "none" { AudioEngine.shared.startNature(k) }
                    }
                }
            }
            slider("mix_voice", \.voice)
            slider("mix_music", \.music)
            slider("mix_nature", \.nature)
            slider("mix_bell", \.bell)
            Text(T("snd_note")).font(.ui(12)).foregroundStyle(Color.muted)
        }
    }

    private func slider(_ key: String, _ kp: WritableKeyPath<Mix, Double>) -> some View {
        HStack {
            Text(T(key)).font(.ui(14)).frame(width: 70, alignment: .leading)
            Slider(value: Binding(get: { store.state.mix[keyPath: kp] }, set: { store.state.mix[keyPath: kp] = $0; AudioEngine.shared.mix = store.state.mix }), in: 0...1)
        }
    }
}

// MARK: - Guided player

struct GuidedPlayerView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    let request: GuidedRequest
    @State private var player: SessionPlayer?
    @State private var showSound = false

    var body: some View {
        ZStack {
            Color.bg.ignoresSafeArea()
            if let p = player { content(p) } else { ProgressView() }
        }
        .onAppear {
            guard player == nil else { return }
            let p = SessionPlayer(request: request, store: store)
            p.onFinish = { m in finish(m) }
            player = p
            p.prepare()
        }
        .sheet(isPresented: $showSound) { ScrollView { SoundPicker(live: true).padding(20) }.presentationDetents([.medium, .large]).background(Color.bg) }
    }

    @ViewBuilder
    private func content(_ p: SessionPlayer) -> some View {
        VStack(spacing: 16) {
            HStack {
                Text(p.title + " · " + T("min_short", ["n": Int((p.total / 60).rounded())])).font(.ui(14, .semibold)).foregroundStyle(Color.muted)
                Spacer()
                Button { endEarly(p) } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).padding(10) }
                    .accessibilityLabel(T("pl_end"))
            }
            Spacer(minLength: 0)
            ZStack {
                if p.isPaced {
                    Orb(breathing: false, scale: p.orbScale, duration: p.phaseDuration)
                } else {
                    Orb(breathing: p.playing)
                }
                Text(clock(p.remaining)).font(.display(40)).foregroundStyle(Color.sageDeep).monospacedDigit()
            }
            .frame(width: 260, height: 260)
            Text(p.phaseLabel).font(.display(30)).foregroundStyle(Color.kesar).frame(minHeight: 40)
            Text(p.captionsOn ? p.caption : " ").font(.display(21)).multilineTextAlignment(.center).frame(minHeight: 110).padding(.horizontal, 10)
                .animation(.easeInOut(duration: 0.6), value: p.caption)
            ProgressView(value: p.progress).tint(Color.sage)
            if p.resumeAt != nil {
                HStack {
                    Button(T("pl_resume")) { p.resume(fromSaved: true) }.buttonStyle(PrimaryButton())
                    Button(T("pl_restart")) { store.state.guidedPos[p.key] = nil; p.resume(fromSaved: false) }.buttonStyle(SecondaryButton())
                }
            } else {
                HStack(spacing: 28) {
                    Button { p.back15() } label: { Image(systemName: "gobackward.15").font(.system(size: 24)) }.accessibilityLabel(T("pl_back15"))
                    Button { p.toggle() } label: {
                        Image(systemName: p.playing ? "pause.fill" : "play.fill").font(.system(size: 30)).foregroundStyle(Color.onSage)
                            .frame(width: 76, height: 76).background(Color.sage, in: Circle())
                    }.accessibilityLabel(p.playing ? T("pl_pause") : T("pl_play"))
                    Button { p.cycleSpeed() } label: { Text(D(p.speed == 1 ? "1" : String(p.speed)) + "×").font(.ui(17, .medium)).frame(minWidth: 44) }
                        .accessibilityLabel(T("pl_speed"))
                }
                .foregroundStyle(Color.sageDeep)
            }
            HStack(spacing: 10) {
                toggle(T("pl_captions"), "captions.bubble", p.captionsOn) { p.captionsOn.toggle() }
                toggle(T("pl_voice"), p.voiceOn ? "speaker.wave.2" : "speaker.slash", p.voiceOn) { p.voiceOn.toggle(); if !p.voiceOn { AudioEngine.shared.stopVoice() } }
                toggle(T("pl_sound"), "music.note", false) { showSound = true }
            }
            Spacer(minLength: 0)
            Text(T("pl_stop_any")).font(.ui(12)).foregroundStyle(Color.muted)
        }
        .padding(20)
    }

    private func toggle(_ label: String, _ icon: String, _ on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon).font(.ui(14, .medium))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .foregroundStyle(on ? Color.onSage : Color.ink)
                .background(on ? Color.sage : Color.surface, in: Capsule())
                .overlay(Capsule().stroke(on ? Color.sage : Color.line))
        }.buttonStyle(.plain)
    }

    private func endEarly(_ p: SessionPlayer) {
        let m = p.end()
        dismiss()
        if m > 0 { let r = router, s = request.script; Task { @MainActor in try? await Task.sleep(for: .milliseconds(700)); r.finished = FinishedSession(minutes: m, kind: "guided", ref: s) } }
    }

    private func finish(_ minutes: Double) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            dismiss()
            try? await Task.sleep(for: .milliseconds(700))
            router.finished = FinishedSession(minutes: minutes, kind: "guided", ref: request.script)
        }
    }
}

// MARK: - Timer run

struct TimerRunView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    let request: TimerRequest
    @State private var session: TimerSession?
    @State private var showSound = false

    var body: some View {
        ZStack {
            Color.bg.ignoresSafeArea()
            if let s = session {
                VStack(spacing: 22) {
                    HStack {
                        Text(T("timer_title") + " · " + T("min_short", ["n": request.minutes])).font(.ui(14, .semibold)).foregroundStyle(Color.muted)
                        Spacer()
                        Button { let m = s.end(); dismiss(); if m > 0 { let r = router; Task { @MainActor in try? await Task.sleep(for: .milliseconds(700)); r.finished = FinishedSession(minutes: m, kind: "timer", ref: nil) } } } label: {
                            Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).padding(10)
                        }.accessibilityLabel(T("pl_end"))
                    }
                    Spacer()
                    ZStack {
                        Circle().stroke(Color.line, lineWidth: 3)
                        Circle().trim(from: 0, to: s.total > 0 ? s.elapsed / s.total : 0).stroke(Color.sage, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                        Orb(breathing: s.playing).padding(40)
                        Text(clock(s.remaining)).font(.display(42)).foregroundStyle(Color.sageDeep).monospacedDigit()
                    }
                    .frame(width: 280, height: 280)
                    Text(s.playing ? T("remaining") : T("paused")).font(.ui(17)).foregroundStyle(Color.muted)
                    Button { s.toggle() } label: {
                        Image(systemName: s.playing ? "pause.fill" : "play.fill").font(.system(size: 30)).foregroundStyle(Color.onSage)
                            .frame(width: 76, height: 76).background(Color.sage, in: Circle())
                    }
                    if !request.silent {
                        Button { showSound = true } label: { Label(T("pl_sound"), systemImage: "music.note") }.buttonStyle(SecondaryButton(small: true))
                    }
                    Spacer()
                    Text(T("pl_stop_any")).font(.ui(12)).foregroundStyle(Color.muted)
                }
                .padding(20)
            }
        }
        .onAppear {
            guard session == nil else { return }
            let s = TimerSession(request: request)
            s.onFinish = { m in
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1))
                    dismiss()
                    try? await Task.sleep(for: .milliseconds(700))
                    router.finished = FinishedSession(minutes: m, kind: "timer", ref: nil)
                }
            }
            session = s
            s.start(store: store)
        }
        .sheet(isPresented: $showSound) { ScrollView { SoundPicker(live: true).padding(20) }.presentationDetents([.medium, .large]).background(Color.bg) }
    }
}

// MARK: - After a session

struct FeelSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let finished: FinishedSession
    @State private var feel = "right"
    @State private var mood: Int?
    @State private var note = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Orb().frame(width: 90, height: 90)
                    Text(T("feel_title")).font(.display(28))
                    Text(T("feel_sub", ["n": Int(finished.minutes)])).foregroundStyle(Color.muted)
                    Flow { ForEach(["long", "right", "more"], id: \.self) { f in Pill(text: T("feel_" + f), selected: feel == f) { feel = f } } }
                    Text(T("mood_q")).font(.ui(14)).foregroundStyle(Color.muted)
                    Flow { ForEach(1...5, id: \.self) { m in Pill(text: T("mood_\(m)"), selected: mood == m) { mood = mood == m ? nil : m } } }
                    TextField(T("note_ph"), text: $note, axis: .vertical)
                        .lineLimit(3...6).padding(12)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line))
                    Button {
                        store.logSession(min: finished.minutes, kind: finished.kind, ref: finished.ref, feel: feel, mood: mood, note: note)
                        dismiss()
                    } label: { Text(T("feel_save")).frame(maxWidth: .infinity) }.buttonStyle(PrimaryButton())
                }
                .padding(20)
            }
            .screen()
        }
        .interactiveDismissDisabled()
    }
}
