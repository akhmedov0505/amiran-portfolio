import Foundation

final class MockProtocol: URLProtocol {
    static var status = 200
    static var contentType = "application/json"
    static var response = Data(#"{"message":{"content":"Привет, Арс"}}"#.utf8)
    static var lastBody: [String: Any] = [:]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var body = request.httpBody
        if body == nil, let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }; var collected = Data(); var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; collected.append(contentsOf: buffer.prefix(n)) }; body = collected
        }
        Self.lastBody = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let reply = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: ["Content-Type":Self.contentType])!
        client?.urlProtocol(self, didReceive: reply, cacheStoragePolicy: .notAllowed); client?.urlProtocol(self, didLoad: Self.response); client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@main struct Tests {
    static var count = 0
    static func check(_ condition: @autoclosure () -> Bool, _ name: String) {
        guard condition() else { print("FAIL: \(name)"); exit(1) }; count += 1
    }
    static func main() async throws {
        let now = ISO8601DateFormatter().date(from: "2026-10-26T07:00:00Z")! // noon Tashkent
        let owner: Int64 = 12345
        let valid = CompanionUpdate.Message(date:Int(now.timeIntervalSince1970),text:"задачи",chat:.init(id:owner,type:"private"),from:.init(id:owner,is_bot:false))
        check(CompanionPolicy.accepts(valid,owner:owner,now:now), "Companion permits current owner in private chat")
        check(!CompanionPolicy.accepts(valid,owner:999,now:now), "Companion rejects other users")
        check(!CompanionPolicy.accepts(valid,owner:owner,now:now.addingTimeInterval(121)), "Companion does not replay stale commands")
        let group = CompanionUpdate.Message(date:valid.date,text:"задачи",chat:.init(id:owner,type:"group"),from:valid.from)
        check(!CompanionPolicy.accepts(group,owner:owner,now:now), "Companion rejects groups")
        let spoof = CompanionUpdate.Message(date:valid.date,text:"задачи",chat:valid.chat,from:.init(id:999,is_bot:false))
        check(!CompanionPolicy.accepts(spoof,owner:owner,now:now), "Companion checks sender as well as chat")
        let bot = CompanionUpdate.Message(date:valid.date,text:"задачи",chat:valid.chat,from:.init(id:owner,is_bot:true))
        check(!CompanionPolicy.accepts(bot,owner:owner,now:now), "Companion rejects bot senders")
        let tomorrow8 = ISO8601DateFormatter().date(from: "2026-10-27T03:00:00Z")!
        check(Dates.parse("разбуди завтра в 8:00", now: now) == tomorrow8, "Russian alarm respects Tashkent")
        check(Dates.parse("wake me tomorrow at 8 am", now: now) == tomorrow8, "English alarm")
        check(Dates.parse("напомни через 5 минут", now: now) == now.addingTimeInterval(300), "Relative reminder")
        check(Dates.parse("in 2 hours", now: now) == now.addingTimeInterval(7200), "English relative reminder")
        check(Dates.parse("разбуди послезавтра в 8", now: now) == tomorrow8.addingTimeInterval(86400), "Day after tomorrow")
        check(Dates.parse("разбуди сегодня в 8", now: now) == nil, "Reject past explicit today")
        check(Dates.parse("напомни завтра", now: now) == nil, "Do not invent missing time")
        check(Dates.parse("в 25:00", now: now) == nil, "Reject invalid hour")
        check(Dates.parse("в 8:99", now: now) == nil, "Reject invalid minute")
        check(Dates.parse("напомни в пятницу в 8", now: now) == nil, "Do not silently replace weekday with tomorrow")
        check(Intent.parse("разбуди завтра в 8:00", now: now) == .alarm(tomorrow8), "Route alarm without LLM")
        check(Intent.parse("ещё пять минут", now: now) == .snooze, "Snooze voice intent")
        check(Intent.parse("напомни завтра", now: now) == .needsTime, "Ask time clarification")
        check(Intent.parse("На каком континенте Африка?", now: now) == .chat, "Homework routed to real model")
        check(Intent.parse("запомни я хочу переехать в Испанию", now: now) == .memory("я хочу переехать в Испанию"), "Explicit memory consent")

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("barbos-tests-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = DataFile(url: root.appendingPathComponent("state.json"))
        var data = AppData(); data.facts = [MemoryFact(title: "Цель", value: "Испания")]
        data.history = [ChatLine(role: "user", text: "Private conversation")]
        var alarm = PlanItem(title: "Wake", date: now, kind: .alarm)
        data.items = [alarm]; try file.save(data)
        var restored = try file.load()
        check(restored.facts == data.facts && restored.items == data.items, "Memory and alarms survive restart")
        check(restored.history.isEmpty, "No chat persisted without consent")
        data.preferences.saveHistory = true; try file.save(data); restored = try file.load()
        check(restored.history == data.history, "History persists with consent")
        data.preferences.saveHistory = false; try file.save(data); restored = try file.load()
        check(restored.history.isEmpty, "Revoking consent removes stored history")
        data.facts[0].value = "Испания и Локо"; try file.save(data)
        restored = try file.load()
        check(restored.facts[0].value == "Испания и Локо", "Memory edit persists")
        data.facts = []; try file.save(data)
        restored = try file.load()
        check(restored.facts.isEmpty, "Memory deletion persists")
        try Data("broken".utf8).write(to: file.url)
        do { _ = try file.load(); check(false, "Corrupt state must report error") } catch { check(true, "Corrupt state is not silently reset") }
        let corrupt = try String(contentsOf: file.url, encoding: .utf8)
        check(corrupt == "broken", "Corrupt file preserved")

        check(Scheduler.due([alarm], now: now, enabled: false).isEmpty, "Proactivity opt-out")
        check(Scheduler.due([alarm], now: now, enabled: true).count == 1, "Due alarm fires")
        alarm.status = .ringing
        let snoozed = Scheduler.snoozed(alarm, now: now)
        check(snoozed.id == alarm.id && snoozed.date == now.addingTimeInterval(300), "Five-minute snooze reuses one alarm")
        check(Scheduler.due([snoozed], now: now.addingTimeInterval(299), enabled: true).isEmpty, "No premature snooze")
        check(Scheduler.due([snoozed], now: now.addingTimeInterval(300), enabled: true).count == 1, "Snooze fires at deadline")
        check(Scheduler.recover([alarm], now: now.addingTimeInterval(30))[0].status == .pending, "Restart recovers interrupted alarm")
        check(Scheduler.recover([alarm], now: now.addingTimeInterval(700))[0].status == .missed, "Stale alarm not replayed as morning wakeup")
        alarm.status = .done
        check(Scheduler.due([alarm], now: now.addingTimeInterval(300), enabled: true).isEmpty, "Completed alarm does not repeat")
        let event = PlanItem(title: "Football", date: now.addingTimeInterval(3600), kind: .event, duration: 120)
        check(Dates.overlaps(event.date.addingTimeInterval(-600), duration: 30, items: [event]).count == 1, "Detect overlap including earlier start")
        check(Dates.overlaps(event.end, duration: 30, items: [event]).isEmpty, "Adjacent events permitted")
        check(Dates.overlaps(event.date, duration: 30, items: [event], except: event.id).isEmpty, "Move ignores own previous interval")
        check(Scheduler.due([event], now: event.date.addingTimeInterval(-600), enabled: true).count == 1, "Event warning ten minutes early")

        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [MockProtocol.self]
        let session = URLSession(configuration: configuration)
        var prefs = Preferences(); prefs.provider = "ollama"; prefs.model = "test-installed-model"
        let lines = [ChatLine(role: "user", text: "Помоги с ДЗ")]
        let fact = MemoryFact(title: "Secret", value: "PrivateMemoryMarker")
        let reply = try await ModelClient.respond(preferences: prefs, lines: lines, facts: [fact], session: session)
        check(reply == "Привет, Арс", "Ollama response decoded from real HTTP contract")
        let sent = String(data: try JSONSerialization.data(withJSONObject: MockProtocol.lastBody), encoding: .utf8)!
        check(!sent.contains("PrivateMemoryMarker"), "Memory excluded without permission")
        prefs.shareMemoryWithModel = true
        _ = try await ModelClient.respond(preferences: prefs, lines: lines, facts: [fact], session: session)
        let withMemory = String(data: try JSONSerialization.data(withJSONObject: MockProtocol.lastBody), encoding: .utf8)!
        check(withMemory.contains("PrivateMemoryMarker"), "Memory shared with explicit permission")
        MockProtocol.status = 500
        do { _ = try await ModelClient.respond(preferences: prefs, lines: lines, facts: [], session: session); check(false, "HTTP errors must not become answers") } catch { check(true, "HTTP error surfaced") }
        prefs.endpoint = "http://example.com"
        do { _ = try await ModelClient.respond(preferences: prefs, lines: lines, facts: [], session: session); check(false, "Reject plaintext remote model") } catch { check(true, "Remote HTTPS required") }
        prefs.provider = "none"
        do { _ = try await ModelClient.respond(preferences: prefs, lines: lines, facts: [], session: session); check(false, "No fake answer without model") } catch { check(true, "Unconnected model clearly reported") }
        check(!VoiceTurn.shouldSubmit(text: "", quietFor: 10), "Silence does not send an empty voice turn")
        check(!VoiceTurn.shouldSubmit(text: "Моя задача", quietFor: 1), "Brief speech pause does not cut the turn")
        check(VoiceTurn.shouldSubmit(text: "Моя задача", quietFor: 3), "Finished voice turn submits after pause")
        check(VoiceTurn.shouldStop(text: "  ", listeningFor: 26), "Silent microphone session times out")
        check(!VoiceTurn.shouldStop(text: "Моя задача", listeningFor: 26), "Recognized speech is not discarded by silence timeout")
        check(Intent.parse("Барбос, открой тг", now: now) == .openApp("тг"), "Open Telegram bypasses model")
        check(Intent.parse("открой Telegram!", now: now) == .openApp("telegram"), "Telegram direct app command")
        check(Intent.parse("Барбос работать.", now: now) == .work, "Voice work command")
        check(Intent.parse("барбос запиши заметку завтра взять форму", now: now) == .note("завтра взять форму"), "Notes voice command")
        check(Intent.parse("напиши Гинаре в тг привет, как дела", now: now) == .telegram("Гинаре", "привет, как дела"), "Recipient and text parsed without model")
        check(Intent.parse("позвони +998901234567", now: now) == .call("+998901234567"), "System call command")
        check(Intent.parse("что ты делал", now: now) == .actions, "Recall actions without model")
        check(WakeWord.command(in: "случайная речь Барбос открой тг") == "открой тг", "Ignore ambient speech before name")
        check(WakeWord.command(in: "Барбос") == "", "Wake name alone recognized")
        check(WakeWord.command(in: "барбоска") == nil, "No wake on name substring")
        check(WakeWord.command(in: "неотправленный разговор") == nil, "Ambient conversation ignored")
        check(WakeWord.command(in: "работать.") == "работать", "Work activation word")
        let aliases = [TelegramAlias(name: "Гинаре", username: "@ginara_test")]
        check(TelegramRecipient.resolve("гинаре", aliases: aliases) == "@ginara_test", "Exact saved alias ignoring case")
        check(TelegramRecipient.resolve("маме", aliases: aliases) == nil, "Unknown recipient never guessed")
        check(TelegramRecipient.resolve("Гинаре", aliases: aliases + aliases) == nil, "Ambiguous recipient blocked")
        check(TelegramRecipient.resolve("@ginara_test", aliases: []) == "@ginara_test", "Explicit username accepted")
        check(TelegramRecipient.resolve("@hello; rm -rf", aliases: []) == nil, "Reject executable-like recipient")
        var persistent = AppData(); persistent.actions = [ActionEntry(title: "Открыть Telegram", detail: "Запуск подтверждён", succeeded: true)]
        persistent.notes = [BarbosNote(title: "Форма", text: "Взять форму")]; persistent.preferences.saveHistory = false; persistent.history = lines
        try file.save(persistent); restored = try file.load()
        check(restored.actions == persistent.actions, "Action memory survives restart independently from chat consent")
        check(restored.notes == persistent.notes, "Notes survive restart")
        check(restored.history.isEmpty, "Actions do not enable chat storage implicitly")
        var legacyObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppData())) as! [String:Any]
        legacyObject["version"] = 2; legacyObject.removeValue(forKey: "actions"); legacyObject.removeValue(forKey: "notes"); legacyObject.removeValue(forKey: "telegramAliases")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacy = try JSONDecoder().decode(AppData.self, from: legacyData)
        check(legacy.facts.isEmpty && legacy.preferences.wakeEnabled == nil, "Version 0.2 files migrate without resetting memory")
        check(VoiceProfile.rate(9) == 0.60 && VoiceProfile.pitch(-1) == 0.75, "Voice settings remain in supported bounds")
        check(!VoiceProfile.speechText("**Привет** [Арс](https://example.com)").contains("https://"), "Do not read markup URLs aloud")
        check(VoiceProfile.speechText("```swift\nprint(1)\n```").contains("Фрагмент кода"), "Do not speak raw source code")
        check(!TurnPolicy.ready("напиши Гинаре в тг привет", quiet: 2, voiceQuiet: 2), "Do not prematurely send a dictated Telegram message")
        check(TurnPolicy.ready("напиши Гинаре в тг привет", quiet: 3.6, voiceQuiet: 1), "Completed message released after deliberate pause")
        check(!TurnPolicy.ready("найди информацию о", quiet: 2, voiceQuiet: 2), "Incomplete thought held")
        check(!TurnPolicy.ready("открой тг", quiet: 4, voiceQuiet: 0.1), "Active speech prevents endpoint")
        check(EchoFilter.isEcho("На связи Арс", spoken: "На связи, Арс. Слушаю."), "Recognize own Russian speech echo")
        check(!EchoFilter.isEcho("Барбос открой Telegram", spoken: "Планы на сегодня пусты"), "Genuine named interruption distinguished")
        var gate = EnergyGate()
        check(!gate.sample(0.002), "Ambient noise not treated as speech")
        check(gate.sample(0.05), "Sustained speech starts local activity detection")
        for _ in 0..<8 { _ = gate.sample(0.001) }
        check(!gate.speaking, "Sustained silence releases gate")
        let localJarvis = try JarvisAddress.base("http://127.0.0.1:8787")
        check(localJarvis.port == 8787, "Jarvis local bridge accepted")
        do { _ = try JarvisAddress.base("http://example.com:8787"); check(false, "Remote bridge must not get local dialog") } catch { check(true, "Remote Jarvis address rejected") }
        do { _ = try JarvisAddress.base("http://user:password@localhost:8787"); check(false, "Credentials in bridge URL forbidden") } catch { check(true, "Jarvis URL userinfo rejected") }
        let frame = try JSONDecoder().decode(JarvisFrame.self, from: Data(#"{"type":"text","ask":"old","delta":"old answer"}"#.utf8))
        check(!frame.belongs(to: "new"), "Stale Jarvis answer ignored")
        MockProtocol.status = 200; MockProtocol.contentType = "audio/mpeg"; MockProtocol.response = Data([73,68,51,0])
        let audio = try await ElevenSpeech.audio(text: "Привет", voiceID: "testVoice", key: "test-key-not-real", session: session)
        check(audio == MockProtocol.response, "ElevenLabs audio contract accepted without fabricating speech")
        check(MockProtocol.lastBody["model_id"] as? String == "eleven_multilingual_v2", "Russian-capable TTS model selected")
        MockProtocol.status = 401; MockProtocol.contentType = "application/json"
        do { _ = try await ElevenSpeech.audio(text: "Привет", voiceID: "testVoice", key: "invalid-test-key", session: session); check(false, "Invalid TTS credentials must not become audio") } catch { check(true, "TTS authorization failure surfaced for native fallback") }
        check(TelegramRecipient.resolve("себе", aliases: []) == "me", "Voice self-test resolves only to own Saved Messages")
        check(Intent.parse("Барбос, открой сайт youtube.com", now: now) == .website("youtube.com"), "Voice website command bypasses model")
        check(Intent.parse("зайди на wikipedia.org", now: now) == .website("wikipedia.org"), "Natural website navigation")
        check(Intent.parse("найди в браузере погоду в Ташкенте", now: now) == .search("погоду в Ташкенте"), "Browser search strips command prefix")
        check(Intent.parse("открой браузер", now: now) == .openApp("браузер"), "Open selected browser")
        check(BrowserLink.website("youtube.com/watch?v=test")?.absoluteString == "https://youtube.com/watch?v=test", "Website preserves path and uses HTTPS")
        check(BrowserLink.website("javascript:alert(1)") == nil, "Do not turn JavaScript into a website command")
        check(BrowserLink.website("https://user:password@example.com") == nil, "Reject website userinfo")
        check(BrowserLink.website("https://") == nil, "Reject empty website")
        check(BrowserLink.search("форма & мяч")?.query?.contains("q=") == true, "Search URL handles literal query characters")
        check(VoiceProfile.pitch(nil) == 1.0 && VoiceProfile.rate(nil) == 0.47, "Natural voice is the default")
        check(BuildInfo.version == "0.8.0" && BuildInfo.features.contains("telegram"), "Executable identifies Telegram release")
        check(Intent.parse("У меня завтра тренировка в 17:00", now: now) == .event("завтра тренировка в 17:00", now.addingTimeInterval(29 * 3600)), "Natural schedule statement creates local event")
        check(Intent.parse("У меня завтра тренировка", now: now) == .needsTime, "Ambiguous schedule statement asks time")
        check(Intent.parse("Барбос, выключи микрофон", now: now) == .standDown, "Voice stand-down without model")
        check(Intent.parse("что ты помнишь обо мне", now: now) == .recallMemory, "Memory recall does not require cloud sharing")
        check(Intent.parse("планы на неделю", now: now) == .week, "Week overview routes to actual calendar")
        var permissions = Preferences(); permissions.proactive = true
        let wake = PlanItem(title: "Пора вставать", date: now, kind: .alarm)
        let taskAlert = PlanItem(title: "ДЗ", date: now, kind: .task)
        check(Proactivity.allows(wake, preferences: permissions), "Existing enabled alarms retain permission")
        permissions.allowAlarms = false
        check(!Proactivity.allows(wake, preferences: permissions), "User can disable wake alarms")
        check(Proactivity.allows(taskAlert, preferences: permissions), "Disabling alarms does not disable tasks")
        permissions.allowTaskAlerts = false
        check(!Proactivity.allows(taskAlert, preferences: permissions), "User can disable task alerts independently")
        permissions.proactive = false; permissions.allowAlarms = true
        check(!Proactivity.allows(wake, preferences: permissions), "Global opt-out overrides scenario permission")
        let greeting = MorningMessage.compose(now: tomorrow8, plans: ["Футбол в 17:00"])
        check(greeting.contains("08:00") && greeting.contains("Футбол"), "Morning greeting includes actual Tashkent time and plans")
        check(greeting.contains("дай ещё пять минут"), "Morning greeting exposes supported snooze dialogue")
        var alarmDialogue = AlarmConversation()
        check(alarmDialogue.begin(current: false), "Alarm enables automatic microphone continuation")
        _ = alarmDialogue.begin(current: true)
        check(!alarmDialogue.end(), "Repeated wake callback retains original microphone preference")
        _ = alarmDialogue.begin(current: true)
        check(alarmDialogue.end(), "Snooze restores an existing hands-free conversation")
        check(Intent.parse("Барбос, позвони мне на телефон",now:now) == .phoneNow, "Own phone command is not a self-call through FaceTime")
        check(Intent.parse("разбуди звонком завтра в 8:00",now:now) == .phoneAlarm(tomorrow8), "Phone wake explicitly selects paid channel")
        check(Intent.parse("разбуди завтра в 8:00",now:now) == .alarm(tomorrow8), "Ordinary alarm remains local and free")
        check(Intent.parse("позвони мне завтра",now:now) == .needsTime, "Ambiguous phone schedule never calls immediately")
        let localPhone = try PhoneAPI.base("http://127.0.0.1:8791")
        check(localPhone.port == 8791, "Local phone service accepted")
        do { _ = try PhoneAPI.base("http://public.example.com"); check(false,"Remote phone token needs HTTPS") } catch { check(true,"Plaintext remote phone token rejected") }
        do { _ = try PhoneAPI.base("https://user:secret@example.com"); check(false,"No token in phone URL") } catch { check(true,"Phone URL credentials rejected") }
        MockProtocol.status = 200; MockProtocol.contentType = "application/json"
        MockProtocol.response = Data(#"{"configured":true,"enabled":false,"own_number":"…4567","daily_limit":5,"speech":false,"message":"Format only; not a real call"}"#.utf8)
        let connection = PhoneCredentials(endpoint:"http://127.0.0.1:8791",token:String(repeating:"x",count:40))
        let health: PhoneHealth = try await PhoneAPI.call("api/health",credentials:connection,session:session)
        check(health.configured && !health.enabled, "Configured service does not imply calls enabled or delivered")
        check(Intent.parse("Барбос, отмени звонки",now:now) == .phoneOff, "Explicit cancellation reaches telephone service without LLM")
        print("PASS: \(count) checks")
    }
}
