import Foundation

struct ChatLine: Codable, Identifiable, Equatable {
    var id = UUID(); var role: String; var text: String; var created = Date()
}
struct MemoryFact: Codable, Identifiable, Equatable {
    var id = UUID(); var title: String; var value: String
}
enum ItemKind: String, Codable, CaseIterable { case task, alarm, event, review }
enum ItemStatus: String, Codable { case pending, ringing, delivered, done, missed }
struct PlanItem: Codable, Identifiable, Equatable {
    var id = UUID(); var title: String; var date: Date; var kind: ItemKind
    var duration = 30; var status: ItemStatus = .pending
    var appleID: String? = nil
    var end: Date { date.addingTimeInterval(Double(duration) * 60) }
    var triggerDate: Date { kind == .event ? date.addingTimeInterval(-600) : date }
}
struct Preferences: Codable, Equatable {
    var saveHistory = false; var speakAnswers = true; var proactive = false
    var notifications = false; var eveningReview = false; var reviewHour = 20
    var language = "ru-RU"; var style = "Живой и спокойный собеседник: коротко, по делу, с тёплым юмором без пафоса"
    var provider = "none"; var model = ""; var endpoint = "http://127.0.0.1:11434"
    var shareMemoryWithModel = false
    var wakeEnabled: Bool? = nil
    var rememberActions: Bool? = nil
    var voiceEngine: String? = nil
    var russianVoiceID: String? = nil
    var englishVoiceID: String? = nil
    var voiceRate: Double? = nil
    var voicePitch: Double? = nil
    var elevenVoiceID: String? = nil
    var reactorStyle: String? = nil
    var jarvisEndpoint: String? = nil
    var interruptByName: Bool? = nil
    var browser: String? = nil
    var allowAlarms: Bool? = nil
    var allowTaskAlerts: Bool? = nil
    var allowEventAlerts: Bool? = nil
    var phoneCallsAllowed: Bool? = nil
    var companionAlerts: Bool? = nil
}
struct AppData: Codable {
    var version = 7; var preferences = Preferences()
    var facts: [MemoryFact] = []; var items: [PlanItem] = []; var history: [ChatLine] = []
    var reviewDay = ""
    var actions: [ActionEntry]? = nil
    var notes: [BarbosNote]? = nil
    var telegramAliases: [TelegramAlias]? = nil
}
struct DataFile {
    let url: URL
    func load() throws -> AppData {
        guard FileManager.default.fileExists(atPath: url.path) else { return AppData() }
        return try JSONDecoder().decode(AppData.self, from: Data(contentsOf: url))
    }
    func save(_ data: AppData) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var copy = data
        if !copy.preferences.saveHistory { copy.history = [] }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(copy).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
struct Dates {
    static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Tashkent")!; return c }
    static func label(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.timeZone = calendar.timeZone; f.dateFormat = "dd.MM HH:mm"; return f.string(from: date)
    }
    static func dayKey(_ date: Date) -> String { let c = calendar.dateComponents([.year,.month,.day], from: date); return "\(c.year!)-\(c.month!)-\(c.day!)" }
    static func matches(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]), let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }
    // Deliberately narrow grammar: never invent a time for an ambiguous command.
    static func parse(_ text: String, now: Date) -> Date? {
        let s = text.lowercased(); let c = calendar
        if let m = matches(#"(?:через|in)\s+(\d+)\s*(минут\w*|minutes?|час\w*|hours?|секунд\w*|seconds?)"#, s), let n = Double(m[1]), n > 0 {
            let unit = m[2]; let scale: Double = unit.hasPrefix("час") || unit.hasPrefix("hour") ? 3600 : unit.hasPrefix("сек") || unit.hasPrefix("second") ? 1 : 60
            guard n * scale <= 366 * 86400 else { return nil }; return now.addingTimeInterval(n * scale)
        }
        guard let m = matches(#"(?:\bв|\bat)\s+(\d{1,2})(?:[:.](\d{2}))?(?:\s*(am|pm))?(?![\d:])"#, s), var h = Int(m[1]) else { return nil }
        let min = Int(m[2]) ?? 0
        if m[3] == "pm", h < 12 { h += 12 }; if m[3] == "am", h == 12 { h = 0 }
        guard h < 24, min < 60 else { return nil }
        if matches(#"(?:понедельник|вторник|сред[ау]|четверг|пятниц[ау]|суббот[ау]|воскресенье|monday|tuesday|wednesday|thursday|friday|saturday|sunday|\d{1,2}[./]\d{1,2}[./]\d{2,4})"#, s) != nil { return nil }
        let afterTomorrow = s.contains("послезавтра") || s.contains("day after tomorrow")
        let tomorrow = !afterTomorrow && (s.contains("завтра") || s.contains("tomorrow"))
        let today = s.contains("сегодня") || s.contains("today")
        let base = c.date(byAdding: .day, value: afterTomorrow ? 2 : tomorrow ? 1 : 0, to: now)!
        guard var result = c.date(bySettingHour: h, minute: min, second: 0, of: base) else { return nil }
        if result <= now { if today || tomorrow || afterTomorrow { return nil }; result = c.date(byAdding: .day, value: 1, to: result)! }
        return result
    }
    static func overlaps(_ date: Date, duration: Int, items: [PlanItem], except: UUID? = nil) -> [PlanItem] {
        let end = date.addingTimeInterval(Double(duration) * 60)
        return items.filter { $0.kind == .event && $0.status != .done && $0.id != except && $0.date < end && $0.end > date }
    }
}
enum Intent: Equatable {
    case phoneOff, phoneNow, phoneAlarm(Date)
    case standDown, recallMemory, week
    case website(String), openApp(String), note(String), work, actions, telegram(String, String), call(String)
    case memory(String), alarm(Date), remind(String, Date), event(String, Date), plans(Bool), tasks, search(String), snooze, dismiss, needsTime, chat
    static func parse(_ text: String, now: Date) -> Intent {
        let s = CommandText.clean(text); let lower = s.lowercased(); let control = lower.trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
        if ["отмени звонки", "отключи телефонные звонки", "перестань мне звонить", "не звони мне"].contains(control) { return .phoneOff }
        if lower.hasPrefix("разбуди") && (lower.contains("звонком") || lower.contains("по телефону")) {
            return Dates.parse(lower,now:now).map(Intent.phoneAlarm) ?? .needsTime
        }
        if lower.hasPrefix("позвони мне") {
            if let date = Dates.parse(lower,now:now) { return .phoneAlarm(date) }
            if ["позвони мне", "позвони мне на телефон", "позвони мне сейчас"].contains(control) { return .phoneNow }
            return .needsTime
        }
        if ["стоп", "выключи микрофон", "перестань слушать", "stop listening"].contains(control) { return .standDown }
        if ["что ты помнишь обо мне", "что ты знаешь обо мне", "моя память", "what do you remember about me"].contains(control) { return .recallMemory }
        if ["планы на неделю", "мои планы на неделю", "покажи неделю", "my week"].contains(control) { return .week }
        if lower.hasPrefix("у меня ") && (lower.contains("завтра") || lower.contains("сегодня")) {
            return Dates.parse(lower, now: now).map { .event(String(s.dropFirst("у меня ".count)), $0) } ?? .needsTime
        }
        if ["работать", "начни работать", "давай работать", "за работу", "work", "start working"].contains(control) { return .work }
        if ["мои действия", "что ты делал", "история действий", "журнал действий", "последние действия", "что ты открывал", "помнишь что ты делал"].contains(control) { return .actions }
        if let m = Dates.matches(#"^(?:открой сайт|зайди на|перейди на|open website)\s+(.+)$"#, s) { return .website(m[1]) }
        if let m = Dates.matches(#"^(?:открой|open)\s+((?:https?://)?[^\s]+\.[^\s]+)$"#, s) { return .website(m[1]) }
        if let m = Dates.matches(#"^(?:найди в браузере|поищи в браузере|поищи|search for)\s+(.+)$"#, s) { return .search(m[1]) }
        if ["открой браузер", "запусти браузер"].contains(control) { return .openApp("браузер") }
        if let m = Dates.matches(#"^(?:открой|запусти|open)\s+(тг|телеграм|телеграмм|telegram|сафари|safari|хром|chrome|заметки|notes)[.!?]?$"#, s) { return .openApp(m[1].lowercased()) }
        if let m = Dates.matches(#"^(?:создай заметку|запиши заметку|заметка|запиши в заметки|сделай заметку|note)[: ,]+(.+)$"#, s) { return .note(m[1]) }
        if let m = Dates.matches(#"^(?:напиши|отправь сообщение)\s+(.+?)\s+в\s+(?:тг|телеграм|телеграмм|telegram)[: ,]+(.+)$"#, s) { return .telegram(m[1].trimmingCharacters(in: .whitespaces), m[2]) }
        if let m = Dates.matches(#"^(?:позвони|набери|call)\s+(.+)$"#, s) { return .call(m[1].trimmingCharacters(in: .whitespaces)) }
        for prefix in ["запомни ", "remember "] where lower.hasPrefix(prefix) { return .memory(String(s.dropFirst(prefix.count))) }
        if lower.contains("ещё пять минут") || lower.contains("еще пять минут") || lower == "snooze" || lower.contains("five more minutes") { return .snooze }
        if ["я встал", "я встала", "уже встал", "i'm up"].contains(control) { return .dismiss }
        if lower.hasPrefix("разбуди") || lower.hasPrefix("wake me") { return Dates.parse(lower, now: now).map(Intent.alarm) ?? .needsTime }
        if lower.hasPrefix("напомни") || lower.hasPrefix("remind me") { return Dates.parse(lower, now: now).map { .remind(s, $0) } ?? .needsTime }
        if lower.hasPrefix("создай событие") || lower.hasPrefix("create event") { return Dates.parse(lower, now: now).map { .event(s, $0) } ?? .needsTime }
        if lower.contains("планы на завтра") || lower.contains("plans tomorrow") { return .plans(true) }
        if lower.contains("планы на сегодня") || lower.contains("plans today") { return .plans(false) }
        if ["мои задачи", "список задач", "my tasks"].contains(control) { return .tasks }
        for prefix in ["найди ", "search "] where lower.hasPrefix(prefix) { return .search(String(s.dropFirst(prefix.count))) }
        return .chat
    }
}

struct Scheduler {
    static func recover(_ items: [PlanItem], now: Date) -> [PlanItem] {
        items.map { item in
            var copy = item
            if copy.status == .ringing { copy.status = now.timeIntervalSince(copy.date) <= 600 ? .pending : .missed }
            return copy
        }
    }
    static func due(_ items: [PlanItem], now: Date, enabled: Bool) -> [PlanItem] {
        guard enabled else { return [] }
        return items.filter { $0.status == .pending && $0.triggerDate <= now }
    }
    static func snoozed(_ item: PlanItem, now: Date) -> PlanItem {
        var result = item; result.date = now.addingTimeInterval(300); result.status = .pending; return result
    }
}

struct VoiceTurn {
    static func shouldSubmit(text: String, quietFor: TimeInterval) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && quietFor > 2.5
    }
    static func shouldStop(text: String, listeningFor: TimeInterval) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && listeningFor > 25
    }
}

struct ActionEntry: Codable, Identifiable, Equatable {
    var id = UUID(); var date = Date(); var title: String; var detail: String; var succeeded: Bool
}
struct BarbosNote: Codable, Identifiable, Equatable {
    var id = UUID(); var title: String; var text: String; var updated = Date()
}
struct TelegramAlias: Codable, Identifiable, Equatable {
    var id = UUID(); var name: String; var username: String
}
struct CommandText {
    static func clean(_ text: String) -> String {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let r = s.range(of: #"^(?:барбос|barbos)[\s,:!—-]+"#, options: [.regularExpression, .caseInsensitive]) else { return s }
        return String(s[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
struct WakeWord {
    // Everything before the wake word is ignored and is never submitted as a command.
    static func command(in text: String) -> String? {
        if let range = text.range(of: #"(?i)(?<![\p{L}\p{N}])(?:барбос|barbos)(?![\p{L}\p{N}])[\s,:!—-]*"#, options: .regularExpression) {
            return String(text[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ["работать", "начни работать", "за работу"].contains(text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))) ? "работать" : nil
    }
}
struct TelegramRecipient {
    static func resolve(_ name: String, aliases: [TelegramAlias]) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["себе", "избранное", "me"].contains(clean.lowercased()) { return "me" }
        let candidate: String
        if clean.hasPrefix("@") { candidate = clean }
        else {
            let found = aliases.filter { $0.name.compare(clean, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
            guard found.count == 1 else { return nil }; candidate = found[0].username
        }
        guard candidate.range(of: #"^@[A-Za-z][A-Za-z0-9_]{3,31}$"#, options: .regularExpression) != nil else { return nil }; return candidate
    }
}

struct VoiceProfile {
    static func rate(_ value: Double?) -> Double { min(0.60, max(0.35, value ?? 0.47)) }
    static func pitch(_ value: Double?) -> Double { min(1.25, max(0.75, value ?? 1.0)) }
    static func speechText(_ text: String) -> String {
        text.replacingOccurrences(of: #"```[\s\S]*?```"#, with: " Фрагмент кода показан в чате. ", options: .regularExpression)
            .replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"[*_`#]"#, with: "", options: .regularExpression)
    }
}
struct TurnPolicy {
    static func delay(_ text: String) -> TimeInterval {
        let clean = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return 6 }
        if Dates.matches(#"(?:^|\s)(?:и|или|но|потому|чтобы|что|в|на|для|с|по|о|об|про|and|or|but|because|to|the|with|for|in|at|about)[,;:—-]?$"#, clean) != nil { return 4.5 }
        if clean.contains("напиши ") || clean.contains("отправь сообщение ") { return 3.5 }
        return clean.split(separator: " ").count < 3 ? 2.5 : 1.4
    }
    static func ready(_ text: String, quiet: TimeInterval, voiceQuiet: TimeInterval) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && quiet >= delay(text) && voiceQuiet >= 0.65
    }
}
struct EnergyGate {
    private(set) var floor: Double = 0.003
    private(set) var speaking = false
    private var above = 0.0
    private var below = 0.0
    mutating func sample(_ rms: Double, seconds: Double = 0.12, guarded: Bool = false) -> Bool {
        let threshold = max(0.009, floor * 2.6 * (guarded ? 2.4 : 1))
        if rms > threshold { above += seconds; below = 0; if above >= 0.11 { speaking = true } }
        else if rms < threshold * 0.6 { below += seconds; above = 0; if below >= 0.65 { speaking = false } }
        if !speaking { floor += (rms - floor) * (rms > floor ? 0.0008 : 0.02); floor = max(0.0001, min(0.03, floor)) }
        return speaking
    }
}
struct EchoFilter {
    static func isEcho(_ heard: String, spoken: String) -> Bool {
        func words(_ s: String) -> Set<String> { Set(s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }) }
        let h = words(heard); let s = words(spoken)
        guard !h.isEmpty, !s.isEmpty else { return false }
        return Double(h.intersection(s).count) / Double(h.count) >= 0.8
    }
}

struct Proactivity {
    static func allows(_ item: PlanItem, preferences: Preferences) -> Bool {
        guard preferences.proactive else { return false }
        switch item.kind {
        case .alarm: return preferences.allowAlarms != false
        case .task: return preferences.allowTaskAlerts != false
        case .event: return preferences.allowEventAlerts != false
        case .review: return preferences.eveningReview
        }
    }
}
struct MorningMessage {
    static func compose(now: Date, plans: [String]) -> String {
        let c = Dates.calendar.dateComponents([.hour,.minute], from: now)
        let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        let summary = plans.isEmpty ? "В подключённом календаре на сегодня записей нет." : "Сегодня: " + plans.prefix(5).joined(separator: "; ") + "."
        return "Доброе утро, Арс! Уже \(time). Пора вставать. \(summary) Готов? Скажи «я встал» или «дай ещё пять минут»."
    }
}

struct AlarmConversation {
    private(set) var previous: Bool?
    mutating func begin(current: Bool) -> Bool {
        if previous == nil { previous = current }
        return true
    }
    mutating func end() -> Bool {
        let result = previous ?? false; previous = nil; return result
    }
}
