import AVFoundation
import MediaPlayer

/// Narration (precise clip playback from packed MP3s), looping music & nature beds with ducking,
/// a synthesized meditation bell and soft breathing tones.
@MainActor
final class AudioEngine {
    static let shared = AudioEngine()

    private let engine = AVAudioEngine()
    private let voiceNode = AVAudioPlayerNode()
    private let fxNode = AVAudioPlayerNode()
    private let voiceFormat = AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1)!
    private let fxFormat = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    private var configured = false

    private var packs: [String: AVAudioPCMBuffer] = [:]
    private var queue: [(AVAudioPCMBuffer, (() -> Void)?)] = []
    private var generation = 0
    private(set) var speaking = false

    private var music: AVAudioPlayer?
    private var nature: AVAudioPlayer?
    private(set) var musicKind = "none"
    private(set) var natureKind = "none"
    var mix = Mix() { didSet { applyMix(fade: 0.2) } }

    private let speech = AVSpeechSynthesizer()
    private let speechDelegate = SpeechDelegate()
    private lazy var bellBuffer: AVAudioPCMBuffer = makeBell()

    // MARK: Setup

    func activate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
        guard !configured else { if !engine.isRunning { try? engine.start() }; return }
        speech.delegate = speechDelegate
        engine.attach(voiceNode); engine.attach(fxNode)
        engine.connect(voiceNode, to: engine.mainMixerNode, format: voiceFormat)
        engine.connect(fxNode, to: engine.mainMixerNode, format: fxFormat)
        engine.prepare()
        try? engine.start()
        configured = true
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in try? self?.engine.start() }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            Task { @MainActor in
                try? AVAudioSession.sharedInstance().setActive(true)
                try? self?.engine.start()
                self?.music?.play(); self?.nature?.play()
            }
        }
        applyMix(fade: 0)
    }

    // MARK: Mix & ducking

    private func applyMix(fade: TimeInterval) {
        voiceNode.volume = Float(mix.voice)
        fxNode.volume = Float(mix.bell)
        let k: Double = speaking ? 0.32 : 1
        music?.setVolume(Float(k * mix.music), fadeDuration: fade)
        nature?.setVolume(Float(k * mix.nature), fadeDuration: fade)
    }

    private func setDuck(_ on: Bool) {
        guard speaking != on else { return }
        speaking = on
        applyMix(fade: on ? 0.35 : 1.4)
    }

    // MARK: Beds

    func startMusic(_ kind: String) {
        musicKind = kind
        music = startLoop("loop-music-\(kind)", old: music, volume: mix.music)
    }

    func startNature(_ kind: String) {
        natureKind = kind
        nature = startLoop("loop-nature-\(kind)", old: nature, volume: mix.nature)
    }

    private func startLoop(_ name: String, old: AVAudioPlayer?, volume: Double) -> AVAudioPlayer? {
        if let old { old.setVolume(0, fadeDuration: 1.5); DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { old.stop() } }
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.numberOfLoops = -1
        p.volume = 0
        p.prepareToPlay(); p.play()
        p.setVolume(Float((speaking ? 0.32 : 1) * volume), fadeDuration: 3)
        return p
    }

    func stopBeds(fade: TimeInterval = 2) {
        for p in [music, nature].compactMap({ $0 }) {
            p.setVolume(0, fadeDuration: fade)
            DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.1) { p.stop() }
        }
        music = nil; nature = nil; musicKind = "none"; natureKind = "none"
    }

    func pauseBeds() { music?.pause(); nature?.pause() }
    func resumeBeds() { music?.play(); nature?.play() }

    // MARK: Voice

    private func clip(_ text: String, voice: String) -> Clip? {
        Content.voices[voice]?[text.trimmingCharacters(in: .whitespacesAndNewlines)]
    }

    private func pack(_ name: String) -> AVAudioPCMBuffer? {
        if let b = packs[name] { return b }
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3"),
              let file = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else { return nil }
        do { try file.read(into: buf) } catch { return nil }
        packs[name] = buf
        return buf
    }

    private func segment(_ src: AVAudioPCMBuffer, start: Double, dur: Double) -> AVAudioPCMBuffer? {
        let sr = src.format.sampleRate
        let from = AVAudioFramePosition(start * sr)
        let count = AVAudioFrameCount(dur * sr)
        guard from >= 0, from + AVAudioFramePosition(count) <= AVAudioFramePosition(src.frameLength),
              let out = AVAudioPCMBuffer(pcmFormat: voiceFormat, frameCapacity: count),
              let s = src.floatChannelData, let d = out.floatChannelData else { return nil }
        memcpy(d[0], s[0] + Int(from), Int(count) * MemoryLayout<Float>.size)
        out.frameLength = count
        return out
    }

    private func prefix(_ voice: String) -> String { voice == "male" ? "m-" : "f-" }

    /// Decode the packs needed for a set of lines ahead of playback.
    func preload(_ texts: [String], voice: String) {
        var names = Set<String>()
        for t in texts { if let c = clip(t, voice: voice) { names.insert(prefix(voice) + c.pack) } }
        for n in names { _ = pack(n) }
    }

    func hasClip(_ text: String, voice: String) -> Bool { clip(text, voice: voice) != nil }

    /// Recorded Marathi narration, or (in English) the device's own voice.
    func canNarrate(_ text: String, voice: String) -> Bool { AppLang.isEN || hasClip(text, voice: voice) }

    func say(_ text: String, voice: String, onEnd: (() -> Void)? = nil) {
        activate()
        guard let c = clip(text, voice: voice), let p = pack(prefix(voice) + c.pack),
              p.format.sampleRate == voiceFormat.sampleRate, p.format.channelCount == 1,
              let seg = segment(p, start: c.start, dur: c.dur) else {
            speakFallback(text, onEnd: onEnd); return
        }
        queue.append((seg, onEnd))
        if !voiceNode.isPlaying || !speaking { playNext() }
    }

    private func playNext() {
        guard !queue.isEmpty else { setDuck(false); return }
        let (buf, onEnd) = queue.removeFirst()
        let gen = generation
        setDuck(true)
        voiceNode.scheduleBuffer(buf, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
                onEnd?()
                self.playNext()
            }
        }
        if !voiceNode.isPlaying { voiceNode.play() }
    }

    func stopVoice() {
        generation += 1
        queue.removeAll()
        voiceNode.stop()
        if speech.isSpeaking { speech.stopSpeaking(at: .immediate) }
        setDuck(false)
    }

    /// Device text-to-speech: English voice in English mode; Marathi (or Hindi) otherwise.
    private func speakFallback(_ text: String, onEnd: (() -> Void)?) {
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.deviceVoice()
        u.rate = AVSpeechUtteranceDefaultSpeechRate * (AppLang.isEN ? 0.9 : 0.85)
        if speech.isSpeaking { speech.stopSpeaking(at: .immediate) }
        let gen = generation
        setDuck(true)
        speechDelegate.current = ObjectIdentifier(u)
        speechDelegate.onFinish = { [weak self] in
            guard let self, self.generation == gen else { return }
            if self.queue.isEmpty && !self.voiceNode.isPlaying { self.setDuck(false) }
            onEnd?()
        }
        speech.speak(u)
    }

    private static func deviceVoice() -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices()
        let prefs = AppLang.isEN ? ["en-IN", "en-GB", "en-US", "en"] : ["mr-IN", "hi-IN"]
        for p in prefs {
            let matches = all.filter { $0.language == p || (p.count == 2 && $0.language.hasPrefix(p)) }
            if let best = matches.max(by: { $0.quality.rawValue < $1.quality.rawValue }) { return best }
        }
        return AVSpeechSynthesisVoice(language: AppLang.isEN ? "en-US" : "hi-IN")
    }

    // MARK: Bell & tones

    func bell(_ level: Float = 0.35) {
        activate()
        fxNode.scheduleBuffer(bellBuffer, at: nil, options: [], completionHandler: nil)
        fxNode.volume = Float(mix.bell) * level / 0.35
        if !fxNode.isPlaying { fxNode.play() }
    }

    func tone(rising: Bool) {
        activate()
        let sr = fxFormat.sampleRate, n = Int(sr * 1.2)
        guard let b = AVAudioPCMBuffer(pcmFormat: fxFormat, frameCapacity: AVAudioFrameCount(n)), let d = b.floatChannelData?[0] else { return }
        b.frameLength = AVAudioFrameCount(n)
        let (f0, f1) = rising ? (220.0, 330.0) : (330.0, 220.0)
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / sr
            let f = t < 0.6 ? f0 * pow(f1 / f0, t / 0.6) : f1
            phase += 2 * .pi * f / sr
            let env = t < 0.08 ? t / 0.08 : exp(-(t - 0.08) * 4.5)
            d[i] = Float(sin(phase) * env * 0.12)
        }
        fxNode.scheduleBuffer(b, at: nil, options: [], completionHandler: nil)
        if !fxNode.isPlaying { fxNode.play() }
    }

    private func makeBell() -> AVAudioPCMBuffer {
        let sr = fxFormat.sampleRate, n = Int(sr * 7)
        let b = AVAudioPCMBuffer(pcmFormat: fxFormat, frameCapacity: AVAudioFrameCount(n))!
        b.frameLength = AVAudioFrameCount(n)
        let d = b.floatChannelData![0]
        let partials: [(Double, Double, Double)] = [(196, 1, 7), (392 * 1.003, 0.5, 5), (588 * 1.01, 0.28, 3.5), (784 * 0.997, 0.18, 2.6), (1046, 0.08, 1.8)]
        for i in 0..<n {
            let t = Double(i) / sr
            var v = 0.0
            for (f, a, dec) in partials {
                let env = t < 0.015 ? t / 0.015 : exp(-(t - 0.015) * 6.9 / dec)
                v += sin(2 * .pi * f * t) * a * env
            }
            d[i] = Float(v * 0.22)
        }
        return b
    }

    // MARK: Lock screen

    func nowPlaying(title: String, duration: Double, elapsed: Double, playing: Bool) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: T("app"),
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
    }

    func clearNowPlaying() { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }
}

/// Reports when device speech finishes or is cancelled (to restore the music and end narration).
final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {
    var onFinish: (@MainActor () -> Void)?
    var current: ObjectIdentifier?
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { fire(utterance) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { fire(utterance) }
    private func fire(_ u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u)
        Task { @MainActor in
            guard id == self.current else { return }
            let f = self.onFinish
            self.onFinish = nil
            f?()
        }
    }
}
