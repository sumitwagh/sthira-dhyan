import Foundation
import Observation
import UIKit
import MediaPlayer

struct GuidedRequest: Identifiable, Hashable {
    let id = UUID()
    let script: String
    let minutes: Double
    let lessonId: String?
}

struct TimerRequest: Identifiable, Hashable {
    let id = UUID()
    let minutes: Int
    let intervalMin: Int
    let silent: Bool
}

struct FinishedSession: Identifiable, Hashable {
    let id = UUID()
    let minutes: Double
    let kind: String
    let ref: String?
}

/// Drives a guided session: walks the timeline, plays narration, paces breathing.
@MainActor
@Observable
final class SessionPlayer {
    let request: GuidedRequest
    let timeline: Timeline
    let voice: String
    let title: String
    let key: String

    var elapsed: Double = 0
    var playing = false
    var speed: Double = 1
    var captionsOn = true
    var voiceOn = true
    var caption = ""
    var phaseLabel = ""
    var orbScale: CGFloat = 0.62
    var phaseDuration: Double = 4
    var resumeAt: Double?

    @ObservationIgnored private var lastIdx = -1
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastTick = Date()
    private let audio = AudioEngine.shared
    @ObservationIgnored private weak var store: Store?
    @ObservationIgnored var onFinish: ((Double) -> Void)?

    init(request: GuidedRequest, store: Store) {
        self.request = request
        self.store = store
        self.voice = store.state.voiceName
        self.timeline = TimelineBuilder.build(request.script, minutes: request.minutes, voice: store.state.voiceName)
        self.title = Content.script(request.script).name
        self.key = "\(request.script)-\(Int(request.minutes))"
        let saved = store.state.guidedPos["\(request.script)-\(Int(request.minutes))"]
        self.resumeAt = saved
        self.caption = saved != nil ? T("pl_resume_q", ["t": clock(saved ?? 0)]) : T("pl_stop_any")
    }

    var total: Double { timeline.total }
    var remaining: Double { max(0, total - elapsed) }
    var progress: Double { total > 0 ? elapsed / total : 0 }
    var isPaced: Bool { timeline.isPaced }

    func prepare() {
        audio.activate()
        if let s = store { audio.mix = s.state.mix; audio.startMusic(s.state.sound.music); audio.startNature(s.state.sound.nature) }
        audio.preload(timeline.events.filter { $0.kind == .voice }.map(\.text), voice: voice)
        setupRemote()
        if resumeAt == nil { play() }
    }

    func resume(fromSaved: Bool) {
        if fromSaved, let r = resumeAt { seek(to: r) }
        resumeAt = nil
        play()
    }

    func play() {
        if elapsed < 0.5 { audio.bell(0.3) }
        playing = true
        lastTick = Date()
        audio.resumeBeds()
        UIApplication.shared.isIdleTimerDisabled = true
        timer?.invalidate()
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        updateNowPlaying()
    }

    func pause() {
        playing = false
        timer?.invalidate(); timer = nil
        audio.stopVoice()
        UIApplication.shared.isIdleTimerDisabled = false
        updateNowPlaying()
    }

    func toggle() { playing ? pause() : play() }

    func cycleSpeed() {
        let s: [Double] = [0.75, 1, 1.25]
        speed = s[((s.firstIndex(of: speed) ?? 1) + 1) % s.count]
    }

    func back15() { seek(to: elapsed - 15) }

    func seek(to t: Double) {
        elapsed = min(max(0, t), total)
        audio.stopVoice()
        var idx = -1
        for (i, e) in timeline.events.enumerated() { if e.t <= elapsed { idx = i } else { break } }
        var v = idx
        while v >= 0, timeline.events[v].kind != .voice { v -= 1 }
        lastIdx = v - 1
        cue()
    }

    private func tick() {
        guard playing else { return }
        let now = Date()
        elapsed = min(total, elapsed + now.timeIntervalSince(lastTick) * speed)
        lastTick = now
        cue()
        if elapsed >= total { finish() }
    }

    private func cue() {
        var idx = -1
        for (i, e) in timeline.events.enumerated() { if e.t <= elapsed { idx = i } else { break } }
        guard idx != lastIdx else { return }
        let from = lastIdx
        lastIdx = idx
        guard idx >= 0 else { return }
        for i in max(0, from + 1)...idx {
            let e = timeline.events[i]
            if i < idx, e.kind == .voice, idx - from > 2 { continue }
            switch e.kind {
            case .phase: if playing { applyPhase(e) }
            case .voice:
                caption = e.text
                if voiceOn, playing { audio.say(e.text, voice: voice) }
            }
        }
    }

    private func applyPhase(_ e: TimelineEvent) {
        phaseDuration = e.dur / speed
        switch e.phase {
        case "in": orbScale = 1; phaseLabel = T("ph_in")
        case "out": orbScale = 0.62; phaseLabel = T("ph_out")
        case "hum": orbScale = 0.62; phaseLabel = T("ph_hum")
        default: phaseLabel = ""
        }
        if !e.voiced, e.phase == "in" || e.phase == "out" { audio.tone(rising: e.phase == "in") }
        if store?.state.haptics == true, e.phase == "in" || e.phase == "out" {
            UIImpactFeedbackGenerator(style: e.phase == "in" ? .medium : .soft).impactOccurred()
        }
    }

    private func finish() {
        playing = false
        timer?.invalidate(); timer = nil
        audio.bell(0.35)
        store?.state.guidedPos[key] = nil
        UIApplication.shared.isIdleTimerDisabled = false
        let a = audio; Task { @MainActor in try? await Task.sleep(for: .seconds(5)); a.stopBeds() }
        audio.clearNowPlaying()
        onFinish?((total / 60).rounded())
    }

    /// Ends early. Returns minutes practised (0 if under a minute).
    func end() -> Double {
        let el = elapsed
        pause()
        audio.stopBeds(fade: 1.2)
        audio.clearNowPlaying()
        if el > 20, el < total - 5 { store?.state.guidedPos[key] = el.rounded(.down) }
        return el >= 60 ? (el / 60).rounded() : 0
    }

    private func updateNowPlaying() { audio.nowPlaying(title: title, duration: total, elapsed: elapsed, playing: playing) }

    private func setupRemote() {
        let rc = MPRemoteCommandCenter.shared()
        rc.playCommand.removeTarget(nil); rc.pauseCommand.removeTarget(nil); rc.togglePlayPauseCommand.removeTarget(nil)
        rc.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.play() }; return .success }
        rc.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        rc.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
    }
}

/// Silent (unguided) meditation timer with interval bells.
@MainActor
@Observable
final class TimerSession {
    let request: TimerRequest
    var elapsed: Double = 0
    var playing = false
    @ObservationIgnored private var nextBell: Double
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastTick = Date()
    private let audio = AudioEngine.shared
    @ObservationIgnored var onFinish: ((Double) -> Void)?

    init(request: TimerRequest) {
        self.request = request
        nextBell = request.intervalMin > 0 ? Double(request.intervalMin * 60) : .infinity
    }

    var total: Double { Double(request.minutes * 60) }
    var remaining: Double { max(0, total - elapsed) }

    func start(store: Store) {
        audio.activate()
        audio.mix = store.state.mix
        if !request.silent { audio.bell(); audio.startMusic(store.state.sound.music); audio.startNature(store.state.sound.nature) }
        play()
    }

    func play() {
        playing = true; lastTick = Date()
        UIApplication.shared.isIdleTimerDisabled = true
        audio.resumeBeds()
        timer?.invalidate()
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func pause() {
        playing = false; timer?.invalidate(); timer = nil
        audio.pauseBeds()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func toggle() { playing ? pause() : play() }

    private func tick() {
        let now = Date()
        elapsed = min(total, elapsed + now.timeIntervalSince(lastTick)); lastTick = now
        if elapsed >= nextBell, elapsed < total - 2 { if !request.silent { audio.bell(0.22) }; nextBell += Double(request.intervalMin * 60) }
        if elapsed >= total {
            playing = false; timer?.invalidate(); timer = nil
            if !request.silent { audio.bell() }
            UIApplication.shared.isIdleTimerDisabled = false
            let a = audio; Task { @MainActor in try? await Task.sleep(for: .seconds(4)); a.stopBeds() }
            onFinish?(Double(request.minutes))
        }
    }

    func end() -> Double {
        let el = elapsed
        pause(); audio.stopBeds(fade: 1.2)
        return el >= 60 ? (el / 60).rounded() : 0
    }
}
