import AppKit
import ApplicationServices

/// Telegram на этом Mac: найти людей, показать черновик, после «да» отправить и проверить.
/// Работает только с аккаунтом `Apps.account`. Если открыт другой или проверить нельзя, ничего не отправляет.
enum TG {
    struct Node: @unchecked Sendable { let el: AXUIElement, role: String, title: String, frame: CGRect }
    struct Fail: Error { let text: String; init(_ t: String) { text = t } }
    static let bundle = "ru.keepcoder.Telegram"

    // MARK: имена
    static func words(_ s: String) -> [String] { s.lowercased().replacingOccurrences(of: "ё", with: "е").split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    /// «Маме» → «мам», «Диме» → «дим»: по началу слова находится любое окончание.
    static func stem(_ w: String) -> String {
        var s = w; while s.count > 3, let l = s.last, "аеиоуыэюяйь".contains(l) { s.removeLast() }; return s
    }
    static func matches(_ name: String, _ title: String) -> Bool {
        let t = words(title), n = words(name); return !n.isEmpty && n.allSatisfy { w in t.contains { $0.hasPrefix(stem(w)) } }
    }

    // MARK: чтение окна
    private static func get(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
    private static func frame(_ e: AXUIElement) -> CGRect {
        var p = CGPoint.zero, s = CGSize.zero
        if let v = get(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; if let v = get(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &s) }
        return CGRect(origin: p, size: s)
    }
    static func value(_ n: Node) -> String { get(n.el, kAXValueAttribute) as? String ?? "" }
    static var app: NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first }
    static func window() -> AXUIElement? {
        guard let pid = app?.processIdentifier else { return nil }; let a = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(a, 1)
        if let w = get(a, kAXMainWindowAttribute) { return (w as! AXUIElement) }; return (get(a, kAXWindowsAttribute) as? [AXUIElement])?.first
    }
    static func nodes() -> [Node] {
        guard let w = window() else { return [] }; var out: [Node] = [], queue = [w], i = 0; let end = Date() + 4
        while i < queue.count, i < 3000, Date() < end {
            let e = queue[i]; i += 1; let role = get(e, kAXRoleAttribute) as? String ?? ""
            var t = get(e, kAXTitleAttribute) as? String ?? ""; if t.isEmpty { t = get(e, kAXDescriptionAttribute) as? String ?? "" }; if t.isEmpty, role == kAXStaticTextRole { t = get(e, kAXValueAttribute) as? String ?? "" }
            if [kAXButtonRole, kAXRadioButtonRole, kAXTextFieldRole, kAXTextAreaRole, kAXStaticTextRole].contains(role) { out.append(Node(el: e, role: role, title: t.trimmingCharacters(in: .whitespacesAndNewlines), frame: frame(e))) }
            queue += get(e, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        return out
    }
    static func wait<T>(_ s: Double, _ f: () -> T?) -> T? { let end = Date() + s; repeat { if let r = f() { return r }; Thread.sleep(forTimeInterval: 0.15) } while Date() < end; return nil }
    @discardableResult static func press(_ n: Node) -> Bool { AXUIElementPerformAction(n.el, kAXPressAction as CFString) == .success }
    private static func tab(_ t: String) -> Node? { nodes().first { $0.role == kAXRadioButtonRole && $0.title == t } }
    static func front() -> Bool {
        DispatchQueue.main.async { app?.activate() }
        return wait(3) { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundle ? true : nil } ?? false
    }

    /// Ставит курсор в поле и проверяет, что он правда там. Пока не там, печатать нельзя.
    static func focus(_ role: String, shortcut: String? = nil) -> Node? {
        func there() -> Node? {
            guard let pid = app?.processIdentifier, NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundle, let f = get(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute) else { return nil }
            let e = f as! AXUIElement; return get(e, kAXRoleAttribute) as? String == role ? Node(el: e, role: role, title: "", frame: frame(e)) : nil
        }
        for i in 0..<4 {
            guard front() else { continue }
            if let n = role == kAXTextAreaRole ? box() : nodes().first(where: { $0.role == role }) { AXUIElementSetAttributeValue(n.el, kAXFocusedAttribute as CFString, kCFBooleanTrue) }
            if let n = wait(0.8, there) { return n }
            if i > 0, let shortcut { _ = Keys.press(shortcut); if let n = wait(0.8, there) { return n } }
        }
        return nil
    }

    // MARK: шаги
    /// Открывает окно и убеждается, что активен нужный аккаунт.
    static func prepare() throws {
        guard AXIsProcessTrusted() else { throw Fail(Apps.needAccess) }
        guard let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { throw Fail("Не нашла Telegram на ноутбуке.") }
        let shown = DispatchSemaphore(value: 0); Task { @MainActor in if Hands.roamer?.free == true { _ = await Hands.open("Telegram") }; shown.signal() }; _ = shown.wait(timeout: .now() + 12)
        NSWorkspace.shared.openApplication(at: u, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        guard let s = wait(12, { tab("Настройки") }) else { throw Fail("Окно Telegram не открылось. Если он просит код-пароль, введи его сам и повтори.") }
        press(s)
        let who = wait(4) { nodes().first { $0.role == kAXButtonRole && $0.title.hasPrefix("Фото ") }.map { String($0.title.dropFirst(5)) } }
        if let c = wait(3, { tab("Чаты") }) { press(c) }
        guard let who else { throw Fail("Не смогла проверить, какой аккаунт открыт в Telegram, поэтому ничего не отправляю.") }
        guard who == Apps.account else { throw Fail("В Telegram открыт аккаунт «\(who)», а писать можно только с \(Apps.account). Переключи аккаунт и повтори.") }
    }
    /// Строки поиска: только свои чаты и контакты, без чужих людей из общего поиска.
    static func search(_ q: String, show: Bool = false) throws -> [Node] {
        if let x = nodes().first(where: { $0.role == kAXButtonRole && $0.title == "Очистить" }) { press(x); Thread.sleep(forTimeInterval: 0.3) }
        if show, let f = nodes().first(where: { $0.role == kAXTextFieldRole })?.frame { Hands.touch(f); Hands.sit(at: f) }
        guard focus(kAXTextFieldRole, shortcut: "cmd+k") != nil else { throw Fail("Не получилось поставить курсор в поиск Telegram.") }
        guard Hands.type(q, in: bundle) else { throw Fail("Ты переключился в другую программу, поэтому я остановилась.") }
        guard wait(2, { nodes().first { $0.role == kAXTextFieldRole && value($0).lowercased() == q.lowercased() } }) != nil else { throw Fail("Не получилось набрать имя в поиске Telegram.") }
        Thread.sleep(forTimeInterval: 1.2); return listed()
    }
    private static func listed() -> [Node] {
        let all = nodes(), field = all.first { $0.role == kAXTextFieldRole }?.frame ?? .zero
        let stop = all.filter { $0.role == kAXStaticTextRole || $0.role == kAXButtonRole }.filter { let t = $0.title.lowercased(); return t.contains("глобальн") || t == "сообщения" || t.hasPrefix("общий поиск") }.map(\.frame.minY).min() ?? .infinity
        return all.filter { $0.role == kAXButtonRole && !$0.title.isEmpty && $0.frame.width > 200 && $0.frame.width < 480 && $0.frame.height >= 36 && $0.frame.height <= 90 && $0.frame.minY > field.maxY && $0.frame.minY < stop && $0.frame.minX < field.maxX }
    }
    static func find(_ name: String) throws -> [String] {
        let q = words(name).map(stem).joined(separator: " "); guard !q.isEmpty else { return [] }
        var seen: [String] = []; for n in try search(q, show: true) where matches(name, n.title) && !seen.contains(n.title) { seen.append(n.title) }; return seen
    }
    static func clear() { if let x = nodes().first(where: { $0.role == kAXButtonRole && $0.title == "Очистить" }) { press(x) } }
    /// Открывает чат по точному названию и сверяет заголовок.
    static func open(_ chat: String) throws {
        let q = words(chat).joined(separator: " "), rows = try search(q).filter { $0.title == chat }
        guard let r = rows.first else { throw Fail("чат «\(chat)» не нашёлся") }
        guard rows.count == 1 else { throw Fail("чатов с названием «\(chat)» несколько, не могу выбрать") }
        Hands.touch(r.frame)
        // Пока шла к чату, список мог измениться: берём строку заново.
        let now = listed().filter { $0.title == chat }; guard now.count == 1, let r = now.first else { throw Fail("список чатов изменился, пока я шла к «\(chat)»") }
        press(r); guard wait(4, { header() == chat ? true : nil }) != nil else { throw Fail("чат «\(chat)» не открылся") }
        clear()
    }
    static func box() -> Node? { nodes().filter { $0.role == kAXTextAreaRole }.max { $0.frame.minY < $1.frame.minY } }
    /// Название открытого чата: самая левая кнопка над перепиской.
    static func header() -> String? {
        guard let w = window(), let b = box() else { return nil }; let top = frame(w).minY
        return nodes().filter { $0.role == kAXButtonRole && (0...30).contains($0.frame.minY - top) && (30...50).contains($0.frame.height) && $0.frame.minX > b.frame.minX - 90 && $0.frame.minX < b.frame.minX && $0.frame.width > 60 }.min { $0.frame.minX < $1.frame.minX }?.title
    }
    static func write(_ text: String, in chat: String, send: Bool) throws {
        try open(chat); Thread.sleep(forTimeInterval: 0.8)
        guard let b = wait(4, box) else { throw Fail("в чат «\(chat)» нельзя написать") }
        guard value(b).isEmpty else { throw Fail("в чате «\(chat)» уже есть твой черновик, я его не трогаю") }
        guard wait(4, { header() == chat ? true : nil }) != nil else { throw Fail("чат «\(chat)» закрылся: сейчас открыт «\(header() ?? "никакой")»") }
        Hands.touch(b.frame); Hands.sit(at: b.frame)
        guard header() == chat, box().map(value) == "" else { throw Fail("в чате «\(chat)» что-то изменилось, пока я шла к полю") }
        guard focus(kAXTextAreaRole) != nil else { throw Fail("не получилось поставить курсор в поле сообщения «\(chat)»") }
        let whole = Hands.type(text, in: bundle)
        let typed = wait(3) { box().map(value) == text ? true : nil } ?? false
        func undo() { if focus(kAXTextAreaRole) != nil { _ = Keys.press("cmd+a"); Thread.sleep(forTimeInterval: 0.15); _ = Keys.press("backspace") } }
        guard whole, typed, wait(2, { header() == chat ? true : nil }) != nil, let b2 = box() else { undo(); throw Fail("текст в чате «\(chat)» набрался неверно, не отправила") }
        let btn = wait(2) { nodes().first { $0.role == kAXButtonRole && $0.title.hasPrefix("Отправить") && $0.title != "Отправить медиа" && $0.frame.minX >= b2.frame.midX } }
        guard send else { print("  кнопка отправки:", btn?.title ?? "нет", "| заголовок:", header() ?? "-"); undo(); Thread.sleep(forTimeInterval: 0.4); print("  после очистки:", box().map(value) ?? "-"); return }
        guard let first = btn else { undo(); throw Fail("не нашла кнопку отправки в чате «\(chat)»") }
        Hands.touch(first.frame)
        // Перед самой отправкой ещё раз: тот же чат, тот же текст.
        guard header() == chat, box().map(value) == text, let btn = nodes().first(where: { $0.role == kAXButtonRole && $0.title == first.title && $0.frame.minX >= b2.frame.midX }) else { throw Fail("в чате «\(chat)» что-то изменилось перед отправкой, не отправила: проверь черновик") }
        press(btn); Hands.done(); guard wait(4, { box().map(value) == "" ? true : nil }) != nil else { throw Fail("не уверена, что сообщение в «\(chat)» ушло, проверь") }
    }
}

/// Просьба из нескольких действий: «открой Telegram и напиши Маме и Диме, что я задержусь».
enum Deed: Equatable { case message([String], String), command(String) }
enum Plan {
    static let verbs = "глянь|посмотри|открой|закрой|запусти|включи|выключи|поставь|сделай|найди|напомни|напиши|скажи|передай|сообщи|предупреди|попроси|отправь|нажми|сверни|спрячь|запиши|покажи|напечатай|переключи|переключись|громкость|заблокируй|следующ"
    static let write = "(?:напиши|скажи|передай|сообщи|предупреди|ответь|отправь(?: сообщение)?)"
    static func upper(_ s: String) -> String { let t = s.trimmingCharacters(in: CharacterSet(charactersIn: " ,.;")); return t.prefix(1).uppercased() + t.dropFirst() }
    /// Простые просьбы разбирает сразу и дословно. nil: нужна модель или это не просьба.
    static func quick(_ s: String) -> [Deed]? {
        // Текст сообщения не режем, пока после «и» не идёт новая команда.
        let mark = "\u{1}", cut = s.replacingOccurrences(of: "(?i)^сначала ", with: "", options: .regularExpression).replacingOccurrences(of: "(?i)(?:,? (?:и|а|а потом|и потом|потом|затем|а затем)|,) (?:потом |затем |ещё )?(?=(?:\(verbs))[а-яё]*(?: |$))", with: mark, options: .regularExpression)
        var out: [Deed] = []
        for p in cut.components(separatedBy: mark).map({ $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,.")) }) where !p.isEmpty {
            if let m = message(p) { out.append(m) } else if let c = known(p) { out.append(.command(c)) } else { return nil }
        }
        if out.count == 1, case .command = out[0] { return nil } // одну команду выполняет обычный разбор
        return out.isEmpty ? nil : out
    }
    static func message(_ p: String) -> Deed? {
        let tg = "(?:(?:в|через) (?:телеграмм?е?|телеге|телегу|telegram) )?"
        guard let g = groups("^\(write) \(tg)([^:@]{2,80}?)(?: (?:в|через) (?:телеграмм?е?|телеге|телегу|telegram))?(?:,? что |: ?)(.+)$", p), !g[2].hasPrefix("//") else { return nil }
        let who = names(g[1]); guard !who.isEmpty, who.allSatisfy({ !["мне", "нам", "себе", "всем", "им", "ему", "ей"].contains($0.lowercased()) && TG.words($0).count <= 3 }) else { return nil }
        return .message(who, upper(g[2]))
    }
    /// Команда в том виде, в каком её понимает обычный разбор: «скажи который час» → «который час».
    static func known(_ p: String) -> String? { [p, p.replacingOccurrences(of: "(?i)^(?:скажи|покажи|глянь|посмотри)(?: мне)?,? ", with: "", options: .regularExpression)].first { Parser.parse($0) != nil } }
    static func names(_ s: String) -> [String] { s.replacingOccurrences(of: "(?i),? и |, ", with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,.")) }.filter { !$0.isEmpty } }
    /// Стоит ли спрашивать модель: есть глагол сообщения или два действия.
    static func maybe(_ s: String) -> Bool {
        let n = (try? NSRegularExpression(pattern: "(?i)(?<![а-яё])(?:\(verbs))"))?.numberOfMatches(in: s, range: NSRange(s.startIndex..., in: s)) ?? 0
        return n >= 2 || groups("(?:^|[ ,])(?:напиши|скажи|передай|сообщи|отправь|попроси|предупреди|позови|спроси) ", s) != nil
    }
    static func many(_ s: String) -> Bool { groups(" (?:и|а|потом|затем) (?:потом |затем |ещё )?(?:\(verbs)|попроси|предупреди|спроси)", s) != nil }
    static let prompt = """
    Ты превращаешь просьбу человека в план для помощника на Mac. Верни только JSON {"steps":[...]}.
    Виды шагов:
    {"do":"message","to":["Маме","Диме"],"text":"..."} — написать людям в Telegram. text пиши от первого лица, готовым к отправке: «напиши Маме, что я задержусь» → «Я задержусь»; «напиши Оле привет» → «Привет». Слова «попроси», «спроси», «предупреди», «позови», «скажи» с именем человека всегда значат message: «попроси Олю полить цветы» → {"do":"message","to":["Олю"],"text":"Полей цветы, пожалуйста"}; «спроси Олю, когда она придёт» → text «Когда ты придёшь?».
    {"do":"command","text":"..."} — другая команда, одна короткая фраза: «открой Safari», «закрой Word», «найди в интернете погоду», «громкость 30», «включи музыку», «напомни через 10 минут позвонить», «сделай скриншот», «в Safari нажми Новая вкладка».
    Имена, числа и сайты бери только из просьбы. Ничего не добавляй от себя. Если это разговор, вопрос или просьба сочинить текст, верни {"steps":[]}.
    """
    static func ask(_ s: String, model: LocalModel) async -> [Deed] {
        let msg: [String: Any] = ["type": "object", "properties": ["do": ["const": "message"], "to": ["type": "array", "items": ["type": "string"]], "text": ["type": "string"]], "required": ["do", "to", "text"]]
        let cmd: [String: Any] = ["type": "object", "properties": ["do": ["const": "command"], "text": ["type": "string"]], "required": ["do", "text"]]
        let format: [String: Any] = ["type": "object", "properties": ["steps": ["type": "array", "items": ["anyOf": [msg, cmd]]]], "required": ["steps"]]
        var body: [String: Any] = ["model": model.id, "stream": false, "keep_alive": "2m", "format": format, "options": Brain.options(model, 250).merging(["temperature": 0]) { $1 }, "messages": [["role": "system", "content": prompt], ["role": "user", "content": String(s.prefix(1500))]]]
        if model.thinks { body["think"] = false }
        var r = URLRequest(url: URL(string: Brain.base + "/api/chat")!, timeoutInterval: 60); r.httpMethod = "POST"; r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (d, _) = try? await URLSession.shared.data(for: r), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let c = (j["message"] as? [String: Any])?["content"] as? String else { return [] }
        return check(c, source: s)
    }
    /// Модель может ошибиться: берём только имена и числа, которые человек правда назвал.
    static func check(_ json: String, source: String) -> [Deed] {
        guard let j = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any], let a = j["steps"] as? [[String: Any]] else { return [] }
        let src = TG.words(source), nums = { (t: String) in Set(TG.words(t).filter { $0.allSatisfy(\.isNumber) }) }
        return a.prefix(8).compactMap { x in
            let t = (x["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty, nums(t).isSubset(of: nums(source)) else { return nil }
            if x["do"] as? String == "message" {
                let to = (x["to"] as? [String] ?? []).filter { n in let w = TG.words(n); return !w.isEmpty && w.allSatisfy { k in src.contains { $0.hasPrefix(TG.stem(k)) } } }
                return to.isEmpty ? nil : .message(to, t)
            }
            return known(t).map(Deed.command)
        }
    }
}
/// Сообщение, которое ждёт ответа человека.
struct Draft { var text: String, left: [String], chats: [String] = [], options: [String] = [], missing: [String] = [], rest: [Deed], at = Date() }
