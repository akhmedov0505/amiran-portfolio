import AVFoundation
import Speech

/// Готовые варианты голоса: тембр (выше единицы звучит моложе) и скорость.
struct VoiceStyle { let title: String, pitch, rate: Double
    static let all = [VoiceStyle(title: "Милая, как у Астры", pitch: 1.5, rate: 0.53), VoiceStyle(title: "Нейтральная, как у Астры", pitch: 1.27, rate: 0.53), VoiceStyle(title: "Звонкий", pitch: 1.2, rate: 0.52), VoiceStyle(title: "Нежный", pitch: 1.12, rate: 0.47), VoiceStyle(title: "Дерзкий", pitch: 1.15, rate: 0.57), VoiceStyle(title: "Взрослый", pitch: 1.0, rate: 0.5)]
}

/// Речь считается на ноутбуке. Тембр меняется вместе с высотой, поэтому голос звучит моложе или ниже, а не как «бурундук» с прежним тембром.
final class Speaker {
    var onChange: (Bool) -> Void = { _ in }, onLevel: (Double) -> Void = { _ in }
    static var volume: Float = 1 // для проверки без звука
    private var watch: NSObjectProtocol?
    private var synth: AVSpeechSynthesizer?, chain: Chain?, token = 0

    final class Chain {
        let engine = AVAudioEngine(), player = AVAudioPlayerNode(), eq = AVAudioUnitEQ(numberOfBands: 2), format: AVAudioFormat
        init(_ rate: Double, pitch: Double, speed: Double) {
            format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
            // Varispeed поднимает высоту вместе с тембром, TimePitch возвращает нормальную скорость.
            let vari = AVAudioUnitVarispeed(), time = AVAudioUnitTimePitch(); vari.rate = Float(pitch); time.rate = Float(speed / pitch); time.overlap = 16
            let low = eq.bands[0], high = eq.bands[1]; low.filterType = .highPass; low.frequency = pitch >= 1 ? 110 : 60; low.bypass = false
            high.filterType = .highShelf; high.frequency = 4500; high.gain = pitch > 1.05 ? 2.5 : 0; high.bypass = false; eq.globalGain = -1.5
            for n in [player, vari, time, eq] as [AVAudioNode] { engine.attach(n) }
            engine.connect(player, to: vari, format: format); engine.connect(vari, to: time, format: format); engine.connect(time, to: eq, format: format); engine.connect(eq, to: engine.mainMixerNode, format: format)
        }
        func prepared(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
            if b.format == format { return b }
            guard let c = AVAudioConverter(from: b.format, to: format), let o = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: b.frameLength), (try? c.convert(to: o, from: b)) != nil else { return nil }; return o
        }
    }
    static func voices() -> [AVSpeechSynthesisVoice] {
        var seen = Set<String>()
        return AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("ru") }.sorted { $0.quality.rawValue > $1.quality.rawValue }.filter { seen.insert($0.name).inserted }
    }
    static func title(_ v: AVSpeechSynthesisVoice) -> String { v.identifier.contains("neural") ? "Елена, нейронный" : v.name }
    /// Высоту в основном поднимает сам синтезатор, а тембр меняем чуть-чуть: выходит звонко и без «бурундука».
    static func timbre(_ pitch: Double) -> Double { pitch > 1.17 ? 1.17 : pitch }
    static func utterance(_ text: String, voice: String, pitch: Double = 1) -> AVSpeechUtterance {
        let clean = String(text.unicodeScalars.filter { !($0.properties.isEmojiPresentation) && !"*_`#✦".unicodeScalars.contains($0) }.map(Character.init))
        let u = AVSpeechUtterance(string: String(clean.prefix(900)))
        u.voice = AVSpeechSynthesisVoice(identifier: voice) ?? voices().first ?? AVSpeechSynthesisVoice(language: "ru-RU"); u.pitchMultiplier = Float(pitch / timbre(pitch)); return u
    }
    static func speed(_ rate: Double) -> Double { min(1.5, max(0.7, 1 + (rate - 0.5) * 2)) }
    func say(_ text: String, voice: String, pitch: Double, rate: Double) {
        stop(); let me = token, s = AVSpeechSynthesizer(), u = Self.utterance(text, voice: voice, pitch: pitch); guard !u.speechString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }; synth = s
        s.write(u) { [weak self] b in
            guard let p = b as? AVAudioPCMBuffer else { return }
            DispatchQueue.main.async {
                guard let self, self.token == me else { return }
                if p.frameLength == 0 { // текст закончился: ждём, пока доиграет хвост
                    guard let c = self.chain, let end = AVAudioPCMBuffer(pcmFormat: c.format, frameCapacity: 2400) else { self.stop(); return }
                    end.frameLength = 2400; c.player.scheduleBuffer(end, completionCallbackType: .dataPlayedBack) { [weak self] _ in DispatchQueue.main.async { if self?.token == me { self?.stop() } } }; return
                }
                if self.chain == nil {
                    let c = Chain(p.format.sampleRate, pitch: min(2, max(0.5, Self.timbre(pitch))), speed: Self.speed(rate))
                    // Громкость кусочками по 1/30 секунды двигает губы
                    c.eq.installTap(onBus: 0, bufferSize: 1024, format: c.format) { [weak self] b, _ in
                        guard let d = b.floatChannelData?[0] else { return }; let n = Int(b.frameLength), size = max(1, Int(c.format.sampleRate / 30))
                        for (i, a) in stride(from: 0, to: n, by: size).enumerated() {
                            var e: Float = 0; let z = min(n, a + size); for k in a..<z { e += d[k] * d[k] }
                            let v = min(1, Double((e / Float(z - a)).squareRoot()) * 7); DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) / 30) { if self?.token == me { self?.onLevel(v) } }
                        }
                    }
                    do { try c.engine.start() } catch { self.stop(); return }
                    c.engine.mainMixerNode.outputVolume = Self.volume; self.chain = c; c.player.play(); self.onChange(true)
                    // Подключили наушники или сменили колонки: замолкает, а не зависает в «говорю».
                    self.watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: c.engine, queue: .main) { [weak self] _ in if self?.token == me { self?.stop() } }
                }
                if let c = self.chain, let q = c.prepared(p) { c.player.scheduleBuffer(q, completionHandler: nil) }
            }
        }
    }
    func stop() {
        if let w = watch { NotificationCenter.default.removeObserver(w); watch = nil }
        token += 1; synth?.stopSpeaking(at: .immediate); synth = nil
        if let c = chain { chain = nil; c.eq.removeTap(onBus: 0); onLevel(0); c.player.stop(); c.engine.stop(); onChange(false) }
    }
}

/// Микрофон включается только по кнопке и сам выключается после паузы.
final class Listener {
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var timer: Timer?
    private var text = ""
    private var finish: ((String?, String?) -> Void)?
    private let rec = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))

    func start(partial: @escaping (String) -> Void, done: @escaping (String?, String?) -> Void) {
        finish = done; text = ""
        SFSpeechRecognizer.requestAuthorization { st in
            AVCaptureDevice.requestAccess(for: .audio) { mic in
                DispatchQueue.main.async {
                    guard st == .authorized, mic else { self.end(error: "Мне нужен доступ к микрофону и распознаванию речи: Системные настройки → Конфиденциальность и безопасность."); return }
                    self.run(partial)
                }
            }
        }
    }
    private func run(_ partial: @escaping (String) -> Void) {
        guard finish != nil else { return }
        guard let rec, rec.isAvailable else { end(error: "Распознавание речи сейчас недоступно."); return }
        let e = AVAudioEngine(), r = SFSpeechAudioBufferRecognitionRequest()
        r.shouldReportPartialResults = true
        if rec.supportsOnDeviceRecognition { r.requiresOnDeviceRecognition = true }
        let f = e.inputNode.outputFormat(forBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0 else { end(error: "Не вижу микрофон."); return }
        e.inputNode.installTap(onBus: 0, bufferSize: 1024, format: f) { b, _ in r.append(b) }
        engine = e; request = r
        task = rec.recognitionTask(with: r) { [weak self] res, err in
            DispatchQueue.main.async {
                guard let self, self.request === r else { return }
                if let res { self.text = res.bestTranscription.formattedString; partial(self.text); self.arm(1.6); if res.isFinal { self.end() } }
                else if err != nil { self.end() }
            }
        }
        do { e.prepare(); try e.start(); arm(7) } catch { end(error: "Не получилось включить микрофон.") }
    }
    private func arm(_ s: Double) { timer?.invalidate(); timer = Timer.scheduledTimer(withTimeInterval: s, repeats: false) { [weak self] _ in self?.end() } }
    func end(error: String? = nil) {
        timer?.invalidate(); timer = nil
        engine?.stop(); engine?.inputNode.removeTap(onBus: 0); engine = nil
        request?.endAudio(); request = nil; task?.cancel(); task = nil
        let f = finish; finish = nil; f?(text.isEmpty ? nil : text, error)
    }
}
