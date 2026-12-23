import Foundation

struct ChatMessage: Codable, Identifiable, Equatable {
    var id = UUID()
    var mine: Bool
    var text: String
}
struct Note: Codable, Identifiable, Equatable { var id = UUID(); var text: String; var date = Date() }
struct Reminder: Codable, Identifiable, Equatable { var id = UUID(); var text: String; var date: Date; var daily: Bool? = nil }

enum StepKind: String, Codable, CaseIterable, Identifiable {
    case app = "Открыть программу", site = "Открыть сайт", say = "Сказать", volume = "Громкость (0–100)"
    case wait = "Подождать (сек)", music = "Включить музыку", dance = "Станцевать"
    var id: String { rawValue }
    var needsValue: Bool { self != .music && self != .dance }
}
struct Step: Codable, Identifiable, Equatable { var id = UUID(); var kind: StepKind = .app; var value = "" }
struct CustomCommand: Codable, Identifiable, Equatable { var id = UUID(); var phrase = ""; var steps: [Step] = [Step()] }

struct TaskItem: Codable, Identifiable, Equatable { var id = UUID(); var text: String; var done = false }
struct WidgetState: Codable, Identifiable, Equatable { var id: String; var on = false; var pinned = false; var x = -1.0; var y = -1.0; var scale = 1.0 }

struct SavedState: Codable {
    var messages: [ChatMessage] = []
    var notes: [Note] = []
    var reminders: [Reminder] = []
    var tasks: [TaskItem] = []
    var commands: [CustomCommand] = []
    var flows: [Flow] = Templates.starter
    var widgets: [WidgetState] = ["clock", "weather", "tasks"].map { WidgetState(id: $0, on: true) }
    var name = "Мия"
    var userName = ""
    var style = "милая и дружелюбная"
    var city = TimeZone.current.identifier.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? ""
    var currency = "RUB"
    var model = "gemma3:4b"
    var speak = true
    var size = 1.0
    var roam = true
    var hands = true
    var mode = "chat"
    var persona = "vrm"
    var wear: [String] = []
    var dye = "lilac"
    var snow = false
    var voice = ""
    var pitch = 1.15
    var rate = 0.5
    init() {}
    // Старые сохранения читаются без потерь: чего нет в файле, берётся по умолчанию.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func g<T: Decodable>(_ k: CodingKeys, _ v: inout T) throws { if let x = try c.decodeIfPresent(T.self, forKey: k) { v = x } }
        try g(.messages, &messages); try g(.notes, &notes); try g(.reminders, &reminders); try g(.tasks, &tasks); try g(.commands, &commands); try g(.widgets, &widgets)
        try g(.name, &name); try g(.userName, &userName); try g(.style, &style); try g(.city, &city); try g(.currency, &currency); try g(.model, &model); try g(.speak, &speak); try g(.size, &size); try g(.roam, &roam); try g(.hands, &hands); try g(.mode, &mode)
        try g(.persona, &persona); try g(.wear, &wear); try g(.dye, &dye); try g(.snow, &snow); try g(.voice, &voice); try g(.pitch, &pitch); try g(.rate, &rate)
        if persona == "astra", name == "Астра" { name = "Луна" }
        if let f = try c.decodeIfPresent([Flow].self, forKey: .flows) { flows = f } else { flows = Templates.starter + commands.map(Flow.init(old:)); commands = [] }
    }
}

enum Disk {
    static let url: URL = {
        if CommandLine.arguments.contains(where: { ["--ask", "--shots", "--roam", "--test", "--hands"].contains($0) }) { return FileManager.default.temporaryDirectory.appendingPathComponent("astra-test-\(getpid()).json") }
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AstraCompanion")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.appendingPathComponent("state.json")
    }()
    static func load() -> SavedState {
        guard let d = try? Data(contentsOf: url) else { return SavedState() }
        if let s = try? JSONDecoder().decode(SavedState.self, from: d) { return s }
        // Не теряем повреждённый файл молча: откладываем копию.
        try? FileManager.default.copyItem(at: url, to: url.deletingLastPathComponent().appendingPathComponent("state-broken-\(Int(Date().timeIntervalSince1970)).json"))
        return SavedState()
    }
    private static var pending: DispatchWorkItem?
    static func later(_ s: SavedState) { pending?.cancel(); let w = DispatchWorkItem { save(s) }; pending = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w) }
    static func save(_ s: SavedState) {
        pending?.cancel()
        var s = s; s.messages = Array(s.messages.suffix(200))
        if let d = try? JSONEncoder().encode(s) { try? d.write(to: url, options: .atomic) }
    }
}
