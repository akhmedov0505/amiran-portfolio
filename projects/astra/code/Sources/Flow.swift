import Foundation
import AppKit

enum NodeGroup: String, CaseIterable { case trigger = "Триггеры", flow = "Управление", action = "Действия" }
enum NodeKind: String, Codable, CaseIterable, Identifiable {
    case phrase, hotkey
    case ifApp, ifTime, ask, delay, loop
    case openURL, openApp, closeApp, openFile, typeText, pressKey, pressItem, telegram, hideAll, notify, say, volume, musicPlay, musicPause, musicNext, note, task, dance, become
    var id: String { rawValue }
    var info: (title: String, icon: String, hint: String, group: NodeGroup) {
        switch self {
        case .phrase: return ("Голосовая фраза", "waveform", "режим игры | пора играть", .trigger)
        case .hotkey: return ("Горячая клавиша", "keyboard", "Alt+Y", .trigger)
        case .ifApp: return ("Программа открыта?", "arrow.triangle.branch", "Spotify", .flow)
        case .ifTime: return ("Сейчас позже, чем", "clock.badge.questionmark", "18:00", .flow)
        case .ask: return ("Спросить меня", "questionmark.bubble", "Начинаем?", .flow)
        case .delay: return ("Задержка, сек", "hourglass", "5", .flow)
        case .loop: return ("Повторить раз", "repeat", "3", .flow)
        case .openURL: return ("Открыть сайт", "link", "youtube.com", .action)
        case .openApp: return ("Открыть программу", "macwindow", "Заметки", .action)
        case .closeApp: return ("Закрыть программу", "xmark.square", "Safari", .action)
        case .openFile: return ("Открыть файл", "doc", "/Users/…/файл.pdf", .action)
        case .typeText: return ("Ввести текст", "character.cursor.ibeam", "lofi hip hop", .action)
        case .pressKey: return ("Нажать клавиши", "command", "Enter или Cmd+T", .action)
        case .pressItem: return ("Нажать в программе", "cursorarrow.click", "Safari: Новая вкладка", .action)
        case .telegram: return ("Черновик в Telegram", "paperplane", "@ник: текст", .action)
        case .hideAll: return ("Спрятать все окна", "eye.slash", "", .action)
        case .notify: return ("Уведомление", "bell", "Готово!", .action)
        case .say: return ("Сказать вслух", "speaker.wave.2", "Привет!", .action)
        case .volume: return ("Громкость, %", "speaker.wave.3", "30", .action)
        case .musicPlay: return ("Включить музыку", "play.fill", "", .action)
        case .musicPause: return ("Пауза музыки", "pause.fill", "", .action)
        case .musicNext: return ("Следующий трек", "forward.fill", "", .action)
        case .note: return ("Создать заметку", "note.text", "Купить молоко", .action)
        case .task: return ("Добавить задачу", "checklist", "Сделать уроки", .action)
        case .dance: return ("Станцевать", "figure.dance", "", .action)
        case .become: return ("Сменить образ", "sparkles", "Джарвис", .action)
        }
    }
    var ports: [String] {
        switch self { case .ifApp, .ifTime: return ["Истина", "Ложь"]; case .ask: return ["Да", "Нет"]; case .loop: return ["Цикл", "Готово"]; default: return [""] }
    }
}
struct Node: Codable, Identifiable, Equatable { var id = UUID(); var kind: NodeKind; var value = ""; var x = 0.0; var y = 0.0 }
struct Link: Codable, Identifiable, Equatable { var id = UUID(); var from: UUID; var port = 0; var to: UUID }

struct Flow: Codable, Identifiable, Equatable {
    var id = UUID(), name = "Новая команда", group = "Без группы", on = true
    var nodes: [Node] = [], links: [Link] = []
    init(_ name: String, group: String = "Без группы", _ nodes: [Node] = [], _ links: [(Int, Int, Int)] = []) {
        self.name = name; self.group = group; self.nodes = nodes
        self.links = links.map { Link(from: nodes[$0.0].id, port: $0.1, to: nodes[$0.2].id) }; arrange()
    }
    static func chain(_ name: String, group: String, _ n: [Node]) -> Flow { Flow(name, group: group, n, (0..<max(0, n.count - 1)).map { ($0, 0, $0 + 1) }) }
    init(old c: CustomCommand) {
        let map: [StepKind: NodeKind] = [.app: .openApp, .site: .openURL, .say: .say, .volume: .volume, .wait: .delay, .music: .musicPlay, .dance: .dance]
        self = .chain(c.phrase.isEmpty ? "Моя команда" : c.phrase, group: "Без группы", [Node(kind: .phrase, value: c.phrase)] + c.steps.map { Node(kind: map[$0.kind]!, value: $0.value) })
    }
    var summary: String { let t = nodes.filter { $0.kind.info.group == .trigger }.count; return "\(t) триг. / \(nodes.count - t) действ." }
    func matches(_ s: String) -> Bool { phrase(s) != nil }
    /// Блок с этой фразой. Фраза, от которой не идёт ни одной линии, ничего не запускает.
    func phrase(_ s: String) -> UUID? {
        !on ? nil : nodes.first { n in n.kind == .phrase && !next(n.id, 0).isEmpty && n.value.split(separator: "|").contains { $0.trimmingCharacters(in: .whitespaces).compare(s, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame } }?.id
    }
    func next(_ id: UUID, _ port: Int) -> [UUID] { links.filter { $0.from == id && $0.port == port }.map(\.to) }
    func canLink(_ a: UUID, _ b: UUID) -> Bool {
        guard a != b, let t = nodes.first(where: { $0.id == b }), t.kind.info.group != .trigger else { return false }
        var seen: Set<UUID> = [], q = [b] // без замкнутых кругов: для повторов есть блок «Повторить»
        while let n = q.popLast() { if n == a { return false }; if seen.insert(n).inserted { q += links.filter { $0.from == n }.map(\.to) } }
        return true
    }
    /// Автораскладка: уровни сверху вниз.
    mutating func arrange() {
        var level: [UUID: Int] = [:]
        for n in nodes { level[n.id] = 0 }
        for _ in 0..<nodes.count { for l in links { if let a = level[l.from], let b = level[l.to], b < a + 1, a < nodes.count { level[l.to] = a + 1 } } }
        var x: [UUID: Double] = [:]
        for lv in 0...(level.values.max() ?? 0) {
            var row = nodes.filter { level[$0.id] == lv }.map(\.id)
            func want(_ id: UUID) -> Double {
                let p = links.filter { $0.to == id }.compactMap { l -> Double? in guard let k = nodes.first(where: { $0.id == l.from })?.kind else { return nil }; return (x[l.from] ?? 0) + (k.ports.count == 2 ? (l.port == 0 ? -105 : 105) : 0) }
                return p.isEmpty ? 0 : p.reduce(0, +) / Double(p.count)
            }
            let w = Dictionary(uniqueKeysWithValues: row.map { ($0, want($0)) }); row.sort { w[$0]! < w[$1]! }
            var last = -1e9; for id in row { let v = max(w[id]!, last + 200); x[id] = v; last = v }
        }
        for i in nodes.indices { nodes[i].x = x[nodes[i].id] ?? 0; nodes[i].y = Double(level[nodes[i].id] ?? 0) * 104 }
    }
}

enum Templates {
    static func n(_ k: NodeKind, _ v: String = "") -> Node { Node(kind: k, value: v) }
    static let starter: [Flow] = [youtube, study, hello]
    static let youtube = Flow("Открыть YouTube и найти", group: "Продуктивность", [n(.hotkey, "Alt+Y"), n(.phrase, "включи лофи"), n(.openURL, "youtube.com/results?search_query=lofi hip hop"), n(.say, "Приятной музыки!")], [(0, 0, 2), (1, 0, 2), (2, 0, 3)])
    static let study = Flow.chain("Режим учёбы", group: "Продуктивность", [n(.phrase, "режим учёбы | пора учиться"), n(.volume, "20"), n(.openApp, "Заметки"), n(.say, "Режим учёбы включён. Я рядом!")])
    static let hello = Flow.chain("Поздороваться", group: "Без группы", [n(.phrase, "поздоровайся"), n(.say, "Привет-привет! Рада тебя видеть.")])
    static let all: [(Flow, String, String)] = [
        (youtube, "play.rectangle.fill", "Музыка для работы по Alt+Y или фразе"), (study, "book.fill", "Тише звук, открыть заметки"),
        (Flow.chain("Режим фокуса (25 мин)", group: "Фокус", [n(.phrase, "режим фокуса"), n(.musicPause), n(.say, "Двадцать пять минут без отвлечений. Поехали!"), n(.delay, "1500"), n(.notify, "25 минут прошло. Отдохни!")]), "timer", "25 минут тишины, потом напомню"),
        (Flow("Включить музыку", group: "Музыка", [n(.phrase, "хочу музыку"), n(.ifApp, "Музыка"), n(.musicPlay), n(.openApp, "Музыка"), n(.delay, "4"), n(.musicPlay)], [(0, 0, 1), (1, 0, 2), (1, 1, 3), (3, 0, 4), (4, 0, 5)]), "music.note", "Если плеер закрыт, сначала откроет"),
        (Flow("Доброе утро", group: "Каждый день", [n(.phrase, "доброе утро"), n(.say, "Доброе утро! Как настроение?"), n(.ask, "Включить музыку?"), n(.musicPlay), n(.say, "Хорошо, посидим в тишине.")], [(0, 0, 1), (1, 0, 2), (2, 0, 3), (2, 1, 4)]), "sun.max.fill", "Поздороваюсь и предложу музыку"),
        (Flow("Вечеринка", group: "Веселье", [n(.phrase, "вечеринка"), n(.volume, "60"), n(.musicPlay), n(.loop, "3"), n(.dance), n(.delay, "8"), n(.say, "Фух, вот это танцы!")], [(0, 0, 1), (1, 0, 2), (2, 0, 3), (3, 0, 4), (4, 0, 5), (3, 1, 6)]), "party.popper.fill", "Музыка погромче и три танца"),
        (hello, "hand.wave.fill", "Самая простая команда")]
    static func fresh(_ f: Flow) -> Flow { // копия с новыми номерами
        var c = f; c.id = UUID(); var m: [UUID: UUID] = [:]
        for i in c.nodes.indices { let u = UUID(); m[c.nodes[i].id] = u; c.nodes[i].id = u }
        c.links = c.links.compactMap { l in guard let a = m[l.from], let b = m[l.to] else { return nil }; return Link(from: a, port: l.port, to: b) }
        return c
    }
}

/// Идёт по связям. act выполняет один блок и возвращает номер выхода.
@MainActor final class Runner {
    var steps = 0
    func run(_ f: Flow, from start: [UUID], act: (Node) async -> Int) async {
        for id in start {
            guard !Task.isCancelled, steps < 1000, let n = f.nodes.first(where: { $0.id == id }) else { return }
            steps += 1
            if n.kind == .loop {
                _ = await act(n)
                for _ in 0..<max(0, min(100, Int(n.value) ?? 1)) { if Task.isCancelled { return }; await run(f, from: f.next(id, 0), act: act) }
                await run(f, from: f.next(id, 1), act: act)
            } else { let p = await act(n); await run(f, from: f.next(id, p), act: act) }
        }
    }
    static func starts(_ f: Flow) -> [UUID] { // со всех триггеров, иначе с верхних блоков
        let all = f.nodes.filter { $0.kind.info.group == .trigger }; var seen: Set<UUID> = []
        // Каждая цепочка по одному разу, даже если к ней ведут и клавиша, и фраза.
        let t = all.filter { let n = f.next($0.id, 0); return !n.isEmpty && !n.allSatisfy(seen.contains) && { seen.formUnion(n); return true }() }
        if !t.isEmpty { return t.map(\.id) }; if let a = all.first { return [a.id] }
        let to = Set(f.links.map(\.to)); return f.nodes.filter { !to.contains($0.id) }.map(\.id)
    }
}

enum Keys {
    static let codes: [String: UInt16] = ["A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9, "B": 11, "Q": 12, "W": 13, "E": 14, "R": 15, "Y": 16, "T": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "8": 28, "0": 29, "O": 31, "U": 32, "I": 34, "P": 35, "L": 37, "J": 38, "K": 40, "N": 45, "M": 46,
        "ENTER": 36, "RETURN": 36, "TAB": 48, "SPACE": 49, "ПРОБЕЛ": 49, "ESC": 53, "BACKSPACE": 51, "LEFT": 123, "RIGHT": 124, "DOWN": 125, "UP": 126, "F1": 122, "F2": 120, "F3": 99, "F4": 118, "F5": 96, "F6": 97, "F7": 98, "F8": 100, "F9": 101, "F10": 109, "F11": 103, "F12": 111,
        "Ё": 50, "`": 50, "~": 50, "§": 10, "[": 33, "Х": 33, "]": 30, "Ъ": 30, "\\": 42, ";": 41, "Ж": 41, "'": 39, "Э": 39, ",": 43, "Б": 43, ".": 47, "Ю": 47, "/": 44, "-": 27, "=": 24,
        "Й": 12, "Ц": 13, "У": 14, "К": 15, "Е": 17, "Н": 16, "Г": 32, "Ш": 34, "Щ": 31, "З": 35, "Ф": 0, "Ы": 1, "В": 2, "А": 3, "П": 5, "Р": 4, "О": 38, "Л": 40, "Д": 37, "Я": 6, "Ч": 7, "С": 8, "М": 9, "И": 11, "Т": 45, "Ь": 46]
    static func parse(_ s: String) -> (UInt16, NSEvent.ModifierFlags)? {
        var t = s.uppercased(); for (a, b) in [("⌥", "ALT+"), ("⌘", "CMD+"), ("⌃", "CTRL+"), ("⇧", "SHIFT+")] { t = t.replacingOccurrences(of: a, with: b) }
        var m: NSEvent.ModifierFlags = [], key: UInt16?
        for p in t.split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) where !p.isEmpty {
            switch p { case "ALT", "OPTION": m.insert(.option); case "CMD", "COMMAND": m.insert(.command); case "CTRL", "CONTROL": m.insert(.control); case "SHIFT": m.insert(.shift)
            default: guard key == nil, let c = codes[p] else { return nil }; key = c }
        }
        return key.map { ($0, m) }
    }
    private static let alone: Set<UInt16> = [50, 10, 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
    /// Ё бывает слева от единицы (50 или 10) и рядом с Enter (42), поэтому слушаем все три места.
    static func places(_ s: String, _ k: UInt16) -> [UInt16] { s.uppercased().hasSuffix("Ё") ? [50, 10, 42] : [k] }
    /// Почему эта клавиша не сработает, или nil, если всё в порядке.
    static func problem(_ s: String) -> String? {
        if s.trimmingCharacters(in: .whitespaces).isEmpty { return "Клавиша не выбрана" }
        guard let (k, m) = parse(s) else { return "Не знаю такую клавишу" }
        return alone.contains(k) || !m.intersection([.command, .option, .control]).isEmpty ? nil : "Добавь Alt, Ctrl или Cmd: иначе этой клавишей нельзя будет печатать"
    }
    /// Название по самой клавише, а не по букве: раскладка не важна.
    static func name(_ k: UInt16, _ m: NSEvent.ModifierFlags) -> String? {
        let nice: [UInt16: String] = [50: "Ё", 36: "Enter", 48: "Tab", 49: "Space", 51: "Backspace", 123: "Left", 124: "Right", 125: "Down", 126: "Up", 33: "[", 30: "]", 42: "\\", 41: ";", 39: "'", 43: ",", 47: "."]
        guard let n = nice[k] ?? codes.filter({ $0.value == k && $0.key.unicodeScalars.allSatisfy(\.isASCII) }).keys.sorted().first ?? codes.first(where: { $0.value == k })?.key else { return nil }
        return [(m.contains(.control), "Ctrl+"), (m.contains(.option), "Alt+"), (m.contains(.shift), "Shift+"), (m.contains(.command), "Cmd+")].filter(\.0).map(\.1).joined() + n
    }
    static func trusted() -> Bool { AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
    static func press(_ s: String) -> Bool {
        guard let (k, m) = parse(s) else { return false }
        var f: CGEventFlags = []; if m.contains(.command) { f.insert(.maskCommand) }; if m.contains(.option) { f.insert(.maskAlternate) }; if m.contains(.control) { f.insert(.maskControl) }; if m.contains(.shift) { f.insert(.maskShift) }
        for d in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: k, keyDown: d); e?.flags = f; e?.post(tap: .cghidEventTap) }
        return true
    }
    static func type(_ s: String) {
        for ch in s { let u = Array(String(ch).utf16); for d in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: d); e?.flags = []; e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u); e?.post(tap: .cghidEventTap) }; usleep(4000) }
    }
}
