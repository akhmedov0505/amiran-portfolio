import SwiftUI
import EventKit
import AVFoundation
import Speech
import UserNotifications
import Combine
#if os(macOS)
import AppKit
#else
import UIKit
#endif

final class NotificationBridge: NSObject, UNUserNotificationCenterDelegate {
    var onOpen: ((String) -> Void)?
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner, .sound]) }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) { DispatchQueue.main.async { self.onOpen?(response.notification.request.identifier) }; completionHandler() }
}

final class SpeechBridge: NSObject, AVSpeechSynthesizerDelegate {
    var onFinish: (() -> Void)?
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { DispatchQueue.main.async { self.onFinish?() } }
}

@MainActor final class Assistant: ObservableObject {
    @Published var input = ""
    @Published var reply = "Арс, я на месте. Могу открыть Telegram, найти что-нибудь в браузере или записать дело. С чего начнём?"
    @Published var listening = false
    @Published var handsFree = false
    @Published var wakeStandby = false
    @Published var wakeStatus = "Отклик по имени выключен"
    var wakeRequest = false
    var wakeAwaitingCommand = false
    var wakeRetryAt = Date.distantPast
    var wakeErrors = 0
    let telegram = TelegramConnection()
    let phone = PhoneConnection()
    let companion = CompanionConnection()
    @Published var busy = false
    @Published var section = "Начать"
    @Published var date = Date().addingTimeInterval(3600)
    @Published var duration = 30
    @Published var saved = ""
    @Published var data = AppData()
    @Published var lines: [ChatLine] = []
    @Published var level: Float = 0
    @Published var storageError: String?
    @Published var calendarSummary = "Нажми «Загрузить из Apple», чтобы дать доступ и увидеть события."
    @Published var alarmID: UUID?
    var alarmConversation = AlarmConversation()
    @Published var proposedEvent: PlanItem?
    @Published var modelStatus = "Модель не проверена"
    let store = EKEventStore()
    let voice = VoiceOutput()
    let jarvis = JarvisConnection()
    @Published var liveReply = ""
    @Published var noiseFloor = 0.003
    var energyGate = EnergyGate()
    var lastVoiceAt = Date()
    var turnSeed = ""
    var interruptionGuardActive = false
    var speechStartedAt = Date()
    var lastTranscriptAt = Date()
    var listeningStarted = Date()
    let engine = AVAudioEngine()
    var request: SFSpeechAudioBufferRecognitionRequest?
    var recognition: SFSpeechRecognitionTask?
    var recognitionID = UUID()
    var voiceConversation = false
    var timer: AnyCancellable?
    var persistenceBlocked = false
    var modelTask: Task<Void, Never>?
    var conversationID = UUID()
    var notificationQueue: Task<Void, Never>?
    var lastReviewSettings = ""
    var pendingCommand: String?
    let notifications = NotificationBridge()
    let folder: URL
    let file: DataFile

    init(folder override: URL? = nil, startTimer: Bool = true) {
        #if os(macOS)
        let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Barbos")
        #else
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Barbos")
        #endif
        folder = override ?? base; file = DataFile(url: folder.appendingPathComponent("state.json"))
        do { data = try file.load()
            if data.version < 5 {
                data.preferences.voicePitch = 1.0; data.preferences.voiceRate = 0.47
                if data.preferences.style == "Дружелюбный, краткий, с лёгким юмором" { data.preferences.style = Preferences().style }
                data.version = 5
            }
            data.items = Scheduler.recover(data.items, now: Date()); lines = data.preferences.saveHistory ? data.history : [] }
        catch { storageError = "Не удалось прочитать память: \(error.localizedDescription). Файл не перезаписан. Открой папку данных и сохрани копию перед восстановлением."; persistenceBlocked = true }
        voice.onFinish = { [weak self] in
            guard let self else { return }
            if self.interruptionGuardActive { self.stopListening(); self.interruptionGuardActive = false }
            guard self.handsFree, self.section == "Голос", !self.listening, !self.busy else { return }
            self.voiceConversation = true; self.startListening()
        }
        voice.onStop = { [weak self] in
            guard let self else { return }; if self.interruptionGuardActive { self.stopListening(); self.interruptionGuardActive = false }
        }
        voice.onStart = { [weak self] in
            guard let self else { return }; self.speechStartedAt = Date()
            if self.data.preferences.interruptByName == true, (self.handsFree || self.data.preferences.wakeEnabled == true), !self.listening, SFSpeechRecognizer.authorizationStatus() == .authorized, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { self.startListening(interruptGuard: true) }
        }
        refresh()
        companion.alerts = data.preferences.companionAlerts == true
        companion.onCommand = { [weak self] text in await self?.receiveCompanion(text) ?? "Барбос закрыт." }
        if startTimer {
            companion.resume()
            UNUserNotificationCenter.current().delegate = notifications
            notifications.onOpen = { [weak self] id in
                guard let self, let uuid = UUID(uuidString: id), let item = self.data.items.first(where: { $0.id == uuid }), item.status == .pending || item.status == .ringing else { return }
                if item.kind == .alarm { self.ring(item.id) } else { self.section = "Задачи" }
            }
            timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.tick() }
            Task { await syncNotifications() }
        }
    }
    @discardableResult func persist() -> Bool {
        guard !persistenceBlocked else { return false }
        data.history = data.preferences.saveHistory ? Array(lines.suffix(500)) : []
        do { try file.save(data); storageError = nil; return true } catch { storageError = "Не удалось сохранить изменения: \(error.localizedDescription)"; return false }
    }
    func settingsChanged() {
        let reviewSettings = "\(data.preferences.eveningReview)-\(data.preferences.reviewHour)-\(data.preferences.proactive)"
        if lastReviewSettings != reviewSettings { data.reviewDay = ""; lastReviewSettings = reviewSettings }
        if !data.preferences.saveHistory { data.history = [] }
        if !data.preferences.proactive || data.preferences.allowAlarms == false { if let id = alarmID { stopAlarm(id) } }
        if !data.preferences.proactive { data.items.removeAll { $0.kind == .review && $0.status == .pending } }
        if !data.preferences.eveningReview { data.items.removeAll { $0.kind == .review && $0.status == .pending } }
        persist(); Task { await syncNotifications() }
    }
    func say(_ text: String, record: Bool = true, forceVoice: Bool = false) {
        reply = text
        if record { lines.append(ChatLine(role: "assistant", text: text)); persist() }
        guard data.preferences.speakAnswers || forceVoice || handsFree else { return }
        if listening { stopListening() }
        voice.stopSpeaking(at: .immediate)
voice.speak(text, preferences: data.preferences)
    }
    func clearHistory() { modelTask?.cancel(); modelTask = nil; busy = false; conversationID = UUID(); lines = []; data.history = []; persist(); reply = "История удалена с этого устройства. Переданные ранее запросы у провайдера этим не удаляются." }
    func refresh() {
        let name = section == "Звонки" ? "calls.md" : section == "Спорт" ? "sport.md" : "schedule.md"
        saved = (try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)) ?? "Пока нет записей."
    }
    func append(_ text: String, to name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try (old + "\n## \(Dates.label(Date()))\n\(text)\n").write(to: url, atomically: true, encoding: .utf8)
        refresh()
    }
    @discardableResult func saveFact(id: UUID? = nil, title: String, value: String) -> Bool {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        let original = data.facts
        if let id, let i = data.facts.firstIndex(where: { $0.id == id }) { data.facts[i].title = title; data.facts[i].value = value }
        else { data.facts.append(MemoryFact(title: title, value: value)) }; if persist() { return true }; data.facts = original; return false
    }
    func removeFact(_ id: UUID) { data.facts.removeAll { $0.id == id }; persist() }
    func stopListening() {
        recognitionID = UUID()
        if engine.isRunning { engine.stop(); engine.inputNode.removeTap(onBus: 0) }
        request?.endAudio(); recognition?.cancel(); recognition = nil; request = nil; listening = false; level = 0; wakeStandby = false
    }
    func toggleListening(conversation: Bool = false) {
        if listening { stopListening(); return }
        voice.stopSpeaking(at: .immediate); voiceConversation = conversation; turnSeed = ""
        SFSpeechRecognizer.requestAuthorization { speech in
            AVCaptureDevice.requestAccess(for: .audio) { mic in
                Task { @MainActor in
                    guard speech == .authorized && mic else { self.handsFree = false; self.say("Разреши микрофон и распознавание речи в настройках конфиденциальности."); return }
                    self.startListening()
                }
            }
        }
    }
    func setVoiceSession(_ enabled: Bool) {
        handsFree = enabled
        if enabled { stopListening(); input = ""; toggleListening(conversation: true) }
        else { stopListening(); voice.stopSpeaking(at: .immediate) }
    }
    func setWakeEnabled(_ enabled: Bool) {
        data.preferences.wakeEnabled = enabled; persist()
        if !enabled { wakeStatus = "Отклик по имени выключен"; if wakeRequest { stopListening() }; wakeRequest = false; wakeAwaitingCommand = false; return }
        wakeErrors = 0; wakeStatus = "Запрашиваю разрешение микрофона"
        SFSpeechRecognizer.requestAuthorization { speech in
            AVCaptureDevice.requestAccess(for: .audio) { mic in
                Task { @MainActor in
                    guard self.data.preferences.wakeEnabled == true else { return }
                    guard speech == .authorized && mic else { self.data.preferences.wakeEnabled = false; self.persist(); self.wakeStatus = "Нужен доступ к микрофону и речи"; return }
                    if !self.listening && !self.busy && !self.voice.isSpeaking { self.startListening(standby: true) }
                }
            }
        }
    }
    func startListening(standby: Bool = false, interruptGuard: Bool = false) {
        guard !listening else { return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: data.preferences.language)), recognizer.isAvailable else { handsFree = false; if standby { wakeRetryAt = Date().addingTimeInterval(10); wakeStatus = "Распознавание сейчас недоступно" } else { say("Распознавание речи сейчас недоступно.") }; return }
        if standby && !recognizer.supportsOnDeviceRecognition { data.preferences.wakeEnabled = false; persist(); wakeStatus = "Отклик по имени требует локального распознавания этого языка. Обычная диктовка остаётся доступной."; return }
        if interruptGuard && !recognizer.supportsOnDeviceRecognition { return }
        interruptionGuardActive = interruptGuard
        wakeRequest = standby; wakeStandby = standby
        if standby { voiceConversation = false; wakeStatus = "Жду «Барбос» · распознавание на Mac" }
        #if os(iOS)
        do { let audio = AVAudioSession.sharedInstance(); try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth]); try audio.setActive(true) } catch { say("Не удалось настроить микрофон."); return }
        #endif
        let req = SFSpeechAudioBufferRecognitionRequest(); req.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        request = req
        let node = engine.inputNode; let format = node.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { handsFree = false; say("Микрофон не найден."); return }
        if voiceConversation && !standby && !interruptGuard { input = turnSeed }
        let seed = turnSeed; turnSeed = ""
        let token = UUID(); recognitionID = token; lastTranscriptAt = Date(); listeningStarted = Date(); lastVoiceAt = Date()
        var lastMeter = Date.distantPast
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            req.append(buffer)
            if Date().timeIntervalSince(lastMeter) > 0.12, let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 {
                lastMeter = Date(); var sum: Float = 0
                for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
                let meter = min(1, sqrt(sum / Float(buffer.frameLength)) * 12)
                let rms = Double(meter / 12)
                Task { @MainActor in if self.recognitionID == token { self.level = meter; let active = self.energyGate.sample(rms, guarded: self.voice.isSpeaking); self.noiseFloor = self.energyGate.floor; if active { self.lastVoiceAt = Date() } } }
            }
        }
        recognition = recognizer.recognitionTask(with: req) { result, error in
            Task { @MainActor in
                guard self.recognitionID == token else { return }
                if let result {
                    let rawTranscript = result.bestTranscription.formattedString
                    if interruptGuard {
                        guard self.voice.isSpeaking, Date().timeIntervalSince(self.speechStartedAt) > 0.35, !EchoFilter.isEcho(rawTranscript, spoken: self.voice.spokenText), let trailing = WakeWord.command(in: rawTranscript) else { return }
                        self.voice.stopSpeaking(at: .immediate); self.stopListening(); self.interruptionGuardActive = false
                        self.handsFree = true; self.voiceConversation = true; self.section = "Голос"; self.turnSeed = trailing; self.startListening(); return
                    }
                    let transcript = seed.isEmpty ? rawTranscript : seed + " " + rawTranscript
                    if standby {
                        if let command = WakeWord.command(in: transcript) {
                            if self.wakeStandby && command.isEmpty { self.wakeAwaitingCommand = true; self.voiceConversation = true; self.say("На связи, Арс. Слушаю.", forceVoice: true); return }
                            if self.wakeStandby { self.wakeStandby = false; self.voiceConversation = true; self.listeningStarted = Date(); self.wakeStatus = "Слушаю поручение"; self.reply = "Слушаю, Арс." }
                            if command != self.input { self.lastTranscriptAt = Date() }; self.input = command
                        }
                    } else {
                        if transcript != self.input { self.lastTranscriptAt = Date() }; self.input = transcript
                    }
                    if result.isFinal {
                        let send = self.voiceConversation && !self.wakeStandby; let captured = self.input
                        self.stopListening()
                        if send && !captured.isEmpty { self.turnSeed = captured; self.voiceConversation = true; self.startListening() }
                        return
                    }
                }
                if let error { self.stopListening(); self.handsFree = false; self.wakeRetryAt = Date().addingTimeInterval(5); self.wakeErrors += 1
                    if self.wakeErrors >= 3 { self.data.preferences.wakeEnabled = false; self.persist(); self.wakeStatus = "Прослушивание приостановлено после ошибок. Включи его снова после проверки микрофона." }
                    if !standby { self.reply = "Распознавание остановлено: \(error.localizedDescription). Текст можно отправить вручную." }
                }
            }
        }
        do { engine.prepare(); try engine.start(); listening = true; if !standby { reply = "Слушаю. Фраза отправится после паузы." } }
        catch { handsFree = false; stopListening(); say("Не удалось запустить микрофон: \(error.localizedDescription)") }
    }
    func openURL(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }
    func search(_ text: String) { searchInBrowser(text) }
    func sendChat() {
        guard !busy else { return }; stopListening()
        var text = CommandText.clean(input); guard !text.isEmpty else { return }
        if let pending = pendingCommand {
            if Dates.parse(text, now: Date()) != nil { text = pending + " " + text }
            pendingCommand = nil
        }
        input = ""; lines.append(ChatLine(role: "user", text: text)); persist()
        switch Intent.parse(text, now: Date()) {
        case .phoneOff: phonePermission(false, announce:true)
        case .phoneNow: say("Звонки отключены. Настрой бесплатные сообщения в разделе «Мой iPhone».")
        case .phoneAlarm: say("Звонки отключены. Скажи «разбуди завтра в восемь» для местного будильника или подключи сообщения на iPhone.")
        case .standDown:
            if let id = alarmID { stopAlarm(id) }; setVoiceSession(false); setWakeEnabled(false); say("Хорошо, микрофон выключен. Я остаюсь в строке меню.")
        case .recallMemory:
            say(data.facts.isEmpty ? "Пока нет сохранённых фактов. Скажи «запомни» и то, что нужно сохранить." : data.facts.map { "\($0.title): \($0.value)" }.joined(separator: "\n"))
        case .week: showWeek()
        case .website(let address): openWebsite(address)
        case .openApp(let name): openApplication(name)
        case .note(let text): saveNote(title: String(text.prefix(60)), text: text)
        case .work: work()
        case .actions: say(actionSummary())
        case .telegram(let recipient, let message): sendTelegram(to: recipient, text: message)
        case .call: say("Звонки отключены. Для сообщений открой Telegram или «Мой iPhone».")
        case .memory(let value): if saveFact(title: "Из разговора", value: value) { say("Запомнил. Посмотреть и исправить можно в разделе «Память».") } else { say(storageError ?? "Не удалось сохранить факт.") }
        case .alarm(let date): addLocal(title: "Пора вставать", date: date, kind: .alarm)
        case .remind(let title, let date): addLocal(title: title, date: date, kind: .task)
        case .event(let title, let date): prepareEvent(title: title, date: date)
        case .tasks: say(taskSummary())
        case .plans(let tomorrow): Task { await plans(tomorrow: tomorrow) }
        case .search(let query): search(query)
        case .snooze: snooze()
        case .dismiss: if let id = alarmID { stopAlarm(id); say("Отлично, Арс. Хорошего дня!") } else { say("Сейчас нет активного будильника.") }
        case .needsTime: pendingCommand = text; say("Укажи время, например: «разбуди завтра в 8:00» или «напомни через 10 минут проверить ДЗ». Даты можно выбрать и в разделе задач.")
        case .chat:
            liveReply = ""; busy = true; let context = lines; let prefs = data.preferences; let facts = data.facts + (data.actions ?? []).suffix(8).map { MemoryFact(title: "Фактическое действие, \(Dates.label($0.date))", value: "\($0.title): \($0.succeeded ? "успех" : "ошибка") — \($0.detail)") }; let token = conversationID
            modelTask = Task {
                defer { if conversationID == token { busy = false } }
                do { let answer = try await ModelClient.respond(preferences: prefs, lines: context, facts: facts, onEvent: { kind, value in
                    Task { @MainActor in guard self.conversationID == token else { return }; if kind == "text" { self.liveReply = value } else { self.modelStatus = "Jarvis: " + value } }
                }); guard !Task.isCancelled, conversationID == token else { return }; modelStatus = "Модель ответила"; liveReply = ""; say(answer) }
                catch { guard !Task.isCancelled, conversationID == token else { return }; modelStatus = "Нет соединения с моделью"; say(error.localizedDescription) }
            }
        }
    }
    func taskSummary() -> String {
        let tasks = data.items.filter { $0.kind == .task && $0.status != .done }.sorted { $0.date < $1.date }
        return tasks.isEmpty ? "В Барбосе нет незавершённых задач. Задачи из Apple загружаются отдельно кнопкой в разделе задач." : tasks.map { "\(Dates.label($0.date)): \($0.title)" }.joined(separator: "\n")
    }
    func addLocal(title: String, date: Date, kind: ItemKind) {
        guard date > Date() else { say("Выбери будущее время."); return }
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { say("Нужно название."); return }
        data.items.append(PlanItem(title: title, date: date, kind: kind)); guard persist() else { data.items.removeLast(); say(storageError ?? "Не удалось сохранить."); return }
        Task { await syncNotifications() }
        rememberAction(kind == .alarm ? "Создать будильник" : "Создать задачу", detail: "\(title), \(Dates.label(date))", succeeded: true)
        say("Сохранил \(kind == .alarm ? "будильник" : "напоминание") в Барбосе на \(Dates.label(date))." + (data.preferences.proactive ? "" : " Чтобы он сработал, включи инициативные напоминания в настройках."))
    }
    func tick(now: Date = Date()) {
        if data.preferences.wakeEnabled == true, !listening, !busy, !voice.isSpeaking, now >= wakeRetryAt {
            let speechAllowed = SFSpeechRecognizer.authorizationStatus() == .authorized
            let micAllowed = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
            if speechAllowed && micAllowed { if handsFree && section == "Голос" { voiceConversation = true; startListening() } else if wakeAwaitingCommand { wakeAwaitingCommand = false; voiceConversation = true; startListening() } else { startListening(standby: true) } }
            else { wakeStatus = "Разреши микрофон и речь: включи отклик по имени в настройках" }
        }
        if listening, wakeStandby, now.timeIntervalSince(listeningStarted) > 50 { stopListening(); wakeRetryAt = now.addingTimeInterval(0.2) }
        if listening, voiceConversation, !wakeStandby, !interruptionGuardActive {
            if !interruptionGuardActive && TurnPolicy.ready(input, quiet: now.timeIntervalSince(lastTranscriptAt), voiceQuiet: now.timeIntervalSince(lastVoiceAt)) { stopListening(); sendChat() }
            else if VoiceTurn.shouldStop(text: input, listeningFor: now.timeIntervalSince(listeningStarted)) { handsFree = false; stopListening(); reply = "Не расслышал. Микрофон выключен; нажми «Говорить», когда будешь готов." }
        }
        guard data.preferences.proactive, (!listening || wakeStandby), !busy else { return }
        if wakeStandby && data.items.contains(where: { $0.status == .pending && $0.triggerDate <= now && Proactivity.allows($0, preferences: data.preferences) }) { stopListening() }
        var changed = false
        for due in Scheduler.due(data.items, now: now, enabled: true).filter({ Proactivity.allows($0, preferences: data.preferences) }) {
            guard let i = data.items.firstIndex(where: { $0.id == due.id }) else { continue }
            let late = now.timeIntervalSince(data.items[i].triggerDate)
            if late > 600 { data.items[i].status = .missed; changed = true; continue }
            let item = data.items[i]
            if item.kind == .alarm { if alarmID == nil { ring(item.id); changed = true } }
            else { data.items[i].status = .delivered; changed = true; let message = item.kind == .review ? "Вечерний обзор. " + taskSummary() : "Напоминаю: " + item.title; companion.alert(message); say(message) }
        }
        if data.preferences.eveningReview {
            let day = Dates.dayKey(now)
            if data.reviewDay != day {
                data.items.removeAll { $0.kind == .review && $0.status == .pending }
                if let when = Dates.calendar.date(bySettingHour: data.preferences.reviewHour, minute: 0, second: 0, of: now), when > now { data.items.append(PlanItem(title: "Вечерний обзор задач", date: when, kind: .review)) }
                data.reviewDay = day; changed = true
                Task { await syncNotifications() }
            }
        }
        if changed { persist() }
    }
    func ring(_ id: UUID) {
        guard data.preferences.proactive, data.preferences.allowAlarms != false, alarmID == nil || alarmID == id, let i = data.items.firstIndex(where: { $0.id == id }) else { return }
        if Date().timeIntervalSince(data.items[i].date) > 600 { data.items[i].status = .missed; persist(); say("Это пропущенный будильник. Поставь новое время."); return }
        guard data.items[i].date <= Date().addingTimeInterval(2) else { return }
        if data.items[i].status != .ringing { companion.alert("Пора вставать, Арс. " + data.items[i].title) }
        data.items[i].status = .ringing; alarmID = id; persist(); section = "Голос"
        handsFree = alarmConversation.begin(current: handsFree); voiceConversation = true
        let start = Dates.calendar.startOfDay(for: Date()); let end = Dates.calendar.date(byAdding: .day, value: 1, to: start)!
        var plans = data.items.filter { $0.date >= start && $0.date < end && [.task, .event].contains($0.kind) && $0.status != .done }.sorted { $0.date < $1.date }.map { "\(Dates.label($0.date)): \($0.title)" }
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            let mirrored = Set(data.items.compactMap(\.appleID))
            plans += store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).filter { !mirrored.contains($0.eventIdentifier ?? "") }.map { "\(Dates.label($0.startDate)): \($0.title ?? "Событие")" }
        }
        say(MorningMessage.compose(now: Date(), plans: plans), forceVoice: true)
    }
    func restoreAlarmConversation() {
        stopListening(); handsFree = alarmConversation.end()
    }
    func testAlarm() {
        guard data.preferences.proactive, data.preferences.allowAlarms != false else { say("Сначала разреши инициативные напоминания и утренние будильники в настройках."); return }
        SFSpeechRecognizer.requestAuthorization { speech in
            AVCaptureDevice.requestAccess(for: .audio) { mic in
                Task { @MainActor in
                    guard speech == .authorized && mic else { self.say("Для проверки голосового диалога разреши микрофон и распознавание речи в настройках macOS. Тест пока не поставлен."); return }
                    self.addLocal(title: "Проверка голосового будильника", date: Date().addingTimeInterval(10), kind: .alarm)
                }
            }
        }
    }
    func showWeek() {
        let start = Dates.calendar.startOfDay(for: Date()); let end = Dates.calendar.date(byAdding: .day, value: 7, to: start)!
        var entries = data.items.filter { $0.date >= start && $0.date < end && $0.status != .done }.sorted { $0.date < $1.date }.map { "\(Dates.label($0.date)): \($0.title)" }
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            let mirrored = Set(data.items.compactMap(\.appleID))
            entries += store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).filter { !mirrored.contains($0.eventIdentifier ?? "") }.map { "\(Dates.label($0.startDate)): \($0.title ?? "Событие") (Apple)" }
        }
        say(entries.isEmpty ? "В подключённом расписании на ближайшие семь дней записей нет. Добавь события или подключи Apple Calendar." : entries.joined(separator: "\n"))
    }

    func stopAlarm(_ id: UUID) {
        voice.stopSpeaking(at: .immediate); alarmID = nil; restoreAlarmConversation()
        if let i = data.items.firstIndex(where: { $0.id == id }) { data.items[i].status = .done }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString]); persist()
    }
    func snooze() {
        guard let id = alarmID, let i = data.items.firstIndex(where: { $0.id == id }) else { say("Сейчас нет активного будильника."); return }
        voice.stopSpeaking(at: .immediate); data.items[i] = Scheduler.snoozed(data.items[i], now: Date()); alarmID = nil; restoreAlarmConversation(); persist()
        Task { await syncNotifications() }; say("Хорошо, напомню через пять минут.")
    }
    func requestNotifications() {
        Task {
            do { data.preferences.notifications = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]); persist(); await syncNotifications(); say(data.preferences.notifications ? "Системные уведомления разрешены." : "Уведомления не разрешены. Их можно включить в настройках системы.") }
            catch { data.preferences.notifications = false; persist(); say("Не удалось включить уведомления: \(error.localizedDescription)") }
        }
    }
    func syncNotifications() async {
        let previous = notificationQueue
        let snapshot = data
        let job = Task { @MainActor in
            await previous?.value
            await applyNotifications(snapshot)
        }
        notificationQueue = job
        await job.value
    }
    private func applyNotifications(_ snapshot: AppData) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests(); center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier))
        guard snapshot.preferences.notifications, snapshot.preferences.proactive else { return }
        for item in snapshot.items.filter({ $0.status == .pending && $0.triggerDate > Date() && Proactivity.allows($0, preferences: snapshot.preferences) }).sorted(by: { $0.date < $1.date }).prefix(60) {
            let content = UNMutableNotificationContent(); content.title = "Барбос"; content.body = item.title; content.sound = .default
            var components = Dates.calendar.dateComponents([.year,.month,.day,.hour,.minute,.second], from: item.triggerDate); components.timeZone = Dates.calendar.timeZone
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            do { try await center.add(UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: trigger)) }
            catch { reply = "Запись сохранена, но системное уведомление не установлено: \(error.localizedDescription)" }
        }
    }
    func prepareEvent(title: String, date: Date) {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, date > Date() else { say("Укажи название и будущее время."); return }
        let item = PlanItem(title: title, date: date, kind: .event, duration: duration)
        let conflicts = Dates.overlaps(date, duration: duration, items: data.items)
        if !conflicts.isEmpty { proposedEvent = item; say("Есть пересечение с: " + conflicts.map(\.title).joined(separator: ", ") + ". Подтверди создание в окне."); return }
        saveEvent(item)
    }
    func saveEvent(_ item: PlanItem) {
        data.items.append(item); guard persist() else { data.items.removeLast(); say(storageError ?? "Не удалось сохранить событие."); return }; Task { await syncNotifications() }; rememberAction("Создать событие", detail: "\(item.title), \(Dates.label(item.date))", succeeded: true); say("Добавил в календарь Барбоса: \(item.title), \(Dates.label(item.date)). Для iCloud используй «Добавить в Apple».")
    }
    func moveItem(_ item: PlanItem, to newDate: Date) {
        guard newDate > Date(), Dates.overlaps(newDate, duration: item.duration, items: data.items, except: item.id).isEmpty else { say("Нельзя перенести: время уже прошло или есть пересечение с локальным событием."); return }
        Task {
            do {
                if let id = item.appleID {
                    if item.kind == .event { guard try await store.requestFullAccessToEvents(), let event = store.event(withIdentifier: id) else { throw ModelFailure(message: "Не найдено событие Apple или нет доступа.") }; event.startDate = newDate; event.endDate = newDate.addingTimeInterval(Double(item.duration) * 60); try store.save(event, span: .thisEvent) }
                    else { guard try await store.requestFullAccessToReminders(), let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { throw ModelFailure(message: "Не найдено напоминание Apple или нет доступа.") }; reminder.dueDateComponents = Dates.calendar.dateComponents([.year,.month,.day,.hour,.minute], from: newDate); reminder.alarms = [EKAlarm(absoluteDate: newDate)]; try store.save(reminder, commit: true) }
                }
                guard let i = data.items.firstIndex(where: { $0.id == item.id }) else { return }; data.items[i].date = newDate; data.items[i].status = .pending; persist(); await syncNotifications(); rememberAction("Перенести запись", detail: "\(item.title) → \(Dates.label(newDate))", succeeded: true); say("Перенёс на \(Dates.label(newDate)).")
            } catch { say(error.localizedDescription) }
        }
    }
    func removeItem(_ item: PlanItem) {
        Task {
            do {
                if let id = item.appleID {
                    if item.kind == .event { guard try await store.requestFullAccessToEvents() else { throw ModelFailure(message: "Нет доступа к Apple Calendar.") }; if let event = store.event(withIdentifier: id) { try store.remove(event, span: .thisEvent) } }
                    else { guard try await store.requestFullAccessToReminders() else { throw ModelFailure(message: "Нет доступа к Напоминаниям.") }; if let reminder = store.calendarItem(withIdentifier: id) as? EKReminder { try store.remove(reminder, commit: true) } }
                }
                if alarmID == item.id { stopAlarm(item.id) }; data.items.removeAll { $0.id == item.id }; persist(); await syncNotifications(); rememberAction("Удалить запись", detail: item.title, succeeded: true); say("Удалил запись.")
            } catch { say(error.localizedDescription) }
        }
    }
    func complete(_ item: PlanItem) {
        Task {
            do {
                if let id = item.appleID, item.kind == .task {
                    guard try await store.requestFullAccessToReminders(), let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { throw ModelFailure(message: "Нет доступа к напоминанию Apple.") }
                    reminder.isCompleted = true; try store.save(reminder, commit: true)
                }
                if alarmID == item.id { stopAlarm(item.id) }
                if let i = data.items.firstIndex(where: { $0.id == item.id }) { data.items[i].status = .done }; persist(); await syncNotifications()
            } catch { say(error.localizedDescription) }
        }
    }
    func addApple(_ item: PlanItem) {
        guard item.appleID == nil, !busy, item.kind == .task || item.kind == .event else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                var identifier: String
                if item.kind == .task {
                    guard try await store.requestFullAccessToReminders(), let cal = store.defaultCalendarForNewReminders() else { throw ModelFailure(message: "Нет доступа или списка Напоминаний по умолчанию.") }
                    let reminder = EKReminder(eventStore: store); reminder.title = item.title; reminder.calendar = cal; reminder.dueDateComponents = Dates.calendar.dateComponents([.year,.month,.day,.hour,.minute], from: item.date); reminder.addAlarm(EKAlarm(absoluteDate: item.date)); try store.save(reminder, commit: true); identifier = reminder.calendarItemIdentifier
                } else {
                    guard try await store.requestFullAccessToEvents(), let cal = store.defaultCalendarForNewEvents else { throw ModelFailure(message: "Нет доступа или календаря Apple по умолчанию.") }
                    let predicate = store.predicateForEvents(withStart: item.date, end: item.end, calendars: nil)
                    guard store.events(matching: predicate).isEmpty else { throw ModelFailure(message: "В Apple Calendar уже есть событие в это время. Перенеси запись или разреши пересечение вручную в Apple Calendar.") }
                    let event = EKEvent(eventStore: store); event.title = item.title; event.calendar = cal; event.startDate = item.date; event.endDate = item.end; event.addAlarm(EKAlarm(relativeOffset: -600)); try store.save(event, span: .thisEvent); identifier = event.eventIdentifier
                }
                if let i = data.items.firstIndex(where: { $0.id == item.id }) { data.items[i].appleID = identifier }; persist(); rememberAction("Сохранить в Apple", detail: item.title, succeeded: true); say("Сохранил в Apple. Синхронизация с телефоном зависит от выбранного iCloud-списка или календаря.")
            } catch { say("Не удалось сохранить в Apple: \(error.localizedDescription)") }
        }
    }
    func plans(tomorrow: Bool) async {
        let day = Dates.calendar.date(byAdding: .day, value: tomorrow ? 1 : 0, to: Date())!; let start = Dates.calendar.startOfDay(for: day); let end = Dates.calendar.date(byAdding: .day, value: 1, to: start)!
        var entries = data.items.filter { $0.date >= start && $0.date < end && $0.status != .done }.map { "\(Dates.label($0.date)): \($0.title)" }
        // Only read Apple Calendar here if access was explicitly granted before.
        if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
            let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            let mirrored = Set(data.items.compactMap(\.appleID)); entries += events.filter { !mirrored.contains($0.eventIdentifier ?? "") }.map { "\(Dates.label($0.startDate)): \($0.title ?? "Событие") (Apple)" }
        }
        say(entries.isEmpty ? "В подключённом расписании на этот день записей нет. Твоё недельное расписание пока хранится отдельно, с неуточнёнными пересечениями." : entries.joined(separator: "\n"))
    }
    func loadAppleCalendar() {
        Task { do { guard try await store.requestFullAccessToEvents() else { say("Нет доступа к Apple Calendar."); return }; let start = Dates.calendar.startOfDay(for: Date()); let end = Dates.calendar.date(byAdding: .day, value: 7, to: start)!
            let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).sorted { $0.startDate < $1.startDate }
            calendarSummary = events.isEmpty ? "В Apple Calendar на ближайшие 7 дней событий нет." : events.map { "\(Dates.label($0.startDate)): \($0.title ?? "Событие")" }.joined(separator: "\n")
        } catch { say(error.localizedDescription) } }
    }
    func loadAppleTasks() {
        Task { do { guard try await store.requestFullAccessToReminders() else { say("Нет доступа к Напоминаниям."); return }
            let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
            let reminders: [EKReminder] = await withCheckedContinuation { continuation in store.fetchReminders(matching: predicate) { continuation.resume(returning: $0 ?? []) } }
            say(reminders.isEmpty ? "В Apple нет незавершённых напоминаний." : reminders.prefix(40).map { $0.title ?? "Задача" }.joined(separator: "\n"))
        } catch { say(error.localizedDescription) } }
    }
    func execute() {
        stopListening(); let text = input.trimmingCharacters(in: .whitespacesAndNewlines); guard !text.isEmpty else { say("Сначала скажи или напиши поручение."); return }
        if ["Звонки", "Расписание", "Спорт"].contains(section) {
            do { try append(text, to: section == "Звонки" ? "calls.md" : section == "Спорт" ? "sport.md" : "schedule.md"); input = ""; say("Сохранил запись.") } catch { say(error.localizedDescription) }; return
        }
        if section == "Открыть" {
            if ["тг", "телеграм", "телеграмм", "telegram"].contains(text.lowercased()) { openApplication("telegram") }
            else if let url = URL(string: text), url.scheme == "https", url.host != nil { openURL(url); say("Открываю сайт.") } else { search(text) }; return
        }
        if section == "Календарь" { prepareEvent(title: text, date: date); input = ""; return }
        if section == "Задачи" { addLocal(title: text, date: date, kind: .task); input = ""; return }
        sendChat()
    }
}
