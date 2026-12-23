import AVFoundation
import Foundation
import Combine
import Security

struct VoiceKey {
    static func save(_ key: String) throws {
        let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"local.ars.barbos.voice", kSecAttrAccount as String:"elevenlabs"]
        let bytes = Data(key.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String:bytes] as CFDictionary)
        if status == errSecItemNotFound { var item = query; item[kSecValueData as String] = bytes; item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly; guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw ModelFailure(message: "Не удалось сохранить ключ голоса в Keychain.") } }
        else if status != errSecSuccess { throw ModelFailure(message: "Keychain не разрешил обновление ключа голоса.") }
    }
    static func load() throws -> String {
        if let key = ProcessInfo.processInfo.environment["ELEVENLABS_API_KEY"], !key.isEmpty { return key }
        var result: CFTypeRef?
        let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"local.ars.barbos.voice", kSecAttrAccount as String:"elevenlabs", kSecReturnData as String:true]
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else { throw ModelFailure(message: "Ключ ElevenLabs не задан или недоступен. Использую голос Apple.") }
        return key
    }
    static func remove() throws {
        let status = SecItemDelete([kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"local.ars.barbos.voice", kSecAttrAccount as String:"elevenlabs"] as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw ModelFailure(message: "Не удалось удалить ключ голоса.") }
    }
}
struct ElevenSpeech {
    static func audio(text: String, voiceID: String, key: String, session: URLSession = .shared) async throws -> Data {
        guard voiceID.range(of: #"^[A-Za-z0-9_-]{1,64}$"#, options: .regularExpression) != nil else { throw ModelFailure(message: "Укажи корректный Voice ID ElevenLabs.") }
        guard text.count <= 4500 else { throw ModelFailure(message: "Ответ слишком длинный для одного запроса ElevenLabs. Прочитаю полностью голосом Apple.") }
        var request = URLRequest(url: URL(string: "https://api.elevenlabs.io/v1/text-to-speech/\(voiceID)?output_format=mp3_44100_128")!)
        request.httpMethod = "POST"; request.timeoutInterval = 25
        request.setValue(key, forHTTPHeaderField: "xi-api-key"); request.setValue("application/json", forHTTPHeaderField: "Content-Type"); request.setValue("audio/mpeg", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["text":text, "model_id":"eleven_multilingual_v2", "voice_settings":["stability":0.5,"similarity_boost":0.75,"style":0.15,"use_speaker_boost":true]])
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode), response.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("audio/") == true, !data.isEmpty else { throw ModelFailure(message: "ElevenLabs не вернул аудио. Использую голос Apple; проверь ключ, Voice ID и лимит сервиса.") }
        return data
    }
}

@MainActor final class VoiceOutput: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    @Published var status = "Голос Apple · готов"
    @Published var phase = "idle"
    @Published var selectedVoice = ""
    let synthesizer = AVSpeechSynthesizer()
    var player: AVAudioPlayer?
    var task: Task<Void, Never>?
    var generation = UUID()
    var spokenText = ""
    var onFinish: (() -> Void)?
    var onStop: (() -> Void)?
    var currentUtterance: AVSpeechUtterance?
    var onStart: (() -> Void)?
    var isSpeaking: Bool { phase == "loading" || synthesizer.isSpeaking || player?.isPlaying == true }
    override init() { super.init(); synthesizer.delegate = self }
    @discardableResult func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        let active = isSpeaking
        generation = UUID(); currentUtterance = nil; task?.cancel(); task = nil; player?.stop(); player = nil; phase = "idle"; spokenText = ""
        let result = synthesizer.stopSpeaking(at: boundary); if active { onStop?() }; return result
    }
    func speak(_ text: String, preferences: Preferences) {
        stopSpeaking(at: .immediate); spokenText = VoiceProfile.speechText(text)
        let token = generation; let clean = spokenText
        if preferences.voiceEngine == "elevenlabs" {
            phase = "loading"; status = "Готовлю нейроголос…"
            task = Task {
                do {
                    let key = try VoiceKey.load(); let audio = try await ElevenSpeech.audio(text: clean, voiceID: preferences.elevenVoiceID ?? "", key: key)
                    guard !Task.isCancelled, generation == token else { return }
                    let p = try AVAudioPlayer(data: audio); p.delegate = self; p.prepareToPlay()
                    guard p.play() else { throw ModelFailure(message: "Не удалось воспроизвести нейроголос. Использую Apple.") }
                    player = p; selectedVoice = "ElevenLabs"; status = "Говорю · ElevenLabs"; phase = "speaking"; onStart?()
                } catch {
                    guard !Task.isCancelled, generation == token else { return }
                    status = error.localizedDescription; native(clean, preferences: preferences, fallback: true)
                }
            }
        } else { native(clean, preferences: preferences) }
    }
    func native(_ text: String, preferences: Preferences, fallback: Bool = false) {
        let language = text.range(of: "[А-Яа-яЁё]", options: .regularExpression) == nil ? "en" : "ru"
        let id = language == "ru" ? preferences.russianVoiceID : preferences.englishVoiceID
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) }
        let best = voices.sorted { score($0) > score($1) }.first
        let chosen = id.flatMap { AVSpeechSynthesisVoice(identifier: $0) }.flatMap { $0.language.hasPrefix(language) ? $0 : nil } ?? best ?? AVSpeechSynthesisVoice(language: language == "ru" ? "ru-RU" : "en-GB")
        let u = AVSpeechUtterance(string: text); u.voice = chosen; u.rate = Float(VoiceProfile.rate(preferences.voiceRate)); u.pitchMultiplier = Float(VoiceProfile.pitch(preferences.voicePitch)); u.volume = 1; u.preUtteranceDelay = 0.03; u.postUtteranceDelay = 0.1
        selectedVoice = chosen?.name ?? "Apple"; if !fallback { status = "Голос Apple · \(selectedVoice)" }; phase = "loading"; currentUtterance = u
        synthesizer.speak(u)
        let token = generation
        task = Task {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled, self.generation == token, self.phase == "loading" else { return }
            self.stopSpeaking(at: .immediate); self.status = "Голос Apple не подтвердил начало воспроизведения. Выбери другой установленный голос или проверь звук системы."
        }
    }
    private func score(_ voice: AVSpeechSynthesisVoice) -> Int { voice.quality.rawValue * 100 + (voice.gender == .male ? 20 : 0) + (voice.name.contains("Daniel") ? 10 : 0) }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) { Task { @MainActor in if self.currentUtterance === utterance { self.phase = "speaking"; self.onStart?() } } }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { Task { @MainActor in if self.currentUtterance === utterance { self.currentUtterance = nil; self.phase = "idle"; self.spokenText = ""; self.onFinish?() } } }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in if self.player === player { self.phase = "idle"; self.player = nil; self.spokenText = ""; self.onFinish?() } } }
}
