import AppKit
import ApplicationServices
import AVFoundation
import Speech

/// Связь с другими программами: меню, кнопки, ввод текста, папки и черновики Telegram.
enum Apps {
    static var front: NSRunningApplication? // последняя программа, в которой работал человек
    static func watch() {
        front = NSWorkspace.shared.frontmostApplication.flatMap { $0.processIdentifier == getpid() ? nil : $0 }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
            if let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, a.processIdentifier != getpid() { front = a }
        }
    }
    static let needAccess = "Для этого мне нужен «Универсальный доступ». Открой «Настройки» → «Подключения» и включи его."
    /// То, что нельзя отменить или что уходит другим людям: только после вопроса.
    static func risky(_ s: String) -> Bool { groups("удал|стер|очист|корзин|сброс|выйти|выход|заверш|выключ|перезагруз|отправ|послать|опубл|оплат|купить|заказ|подпис|установ|перезапис|замен|delete|remove|erase|trash|clear|reset|log ?out|sign ?out|quit|shut|restart|send|post|publish|pay|buy|order|subscribe|install|replace|discard|don.t save|не сохранять", s) != nil }

    private static func get(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
    private static func kids(_ e: AXUIElement) -> [AXUIElement] { get(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    static func score(_ have: String, _ want: String) -> Int { let h = Mac.norm(have), w = Mac.norm(want); return w.count < 2 || h.isEmpty ? 0 : h == w ? 100 : h.hasPrefix(w) ? 70 - min(30, h.count - w.count) : w.count >= 4 && h.contains(w) ? 35 - min(20, h.count - w.count) : 0 }
    struct Hit: @unchecked Sendable { let el: AXUIElement, title: String }

    /// Ищет пункт меню, а если его нет, кнопку в окне. Поля с паролями не читает.
    static func find(_ pid: pid_t, _ what: String) -> Hit? {
        let app = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(app, 1)
        var best: (Int, Hit)?, seen = 0; let end = Date() + 6
        func look(_ e: AXUIElement, _ roles: Set<String>, _ depth: Int) {
            seen += 1; if depth > 24 || seen > 4000 || Date() > end || best?.0 == 100 { return }
            let role = get(e, kAXRoleAttribute) as? String ?? ""
            if roles.contains(role) {
                let nested = role == kAXMenuItemRole && !kids(e).isEmpty
                if !nested { for a in [kAXTitleAttribute, kAXDescriptionAttribute] { if let t = get(e, a) as? String { let n = score(t, what); if n > (best?.0 ?? 0), get(e, kAXEnabledAttribute) as? Bool != false { best = (n, Hit(el: e, title: t)) } } } }
            }
            for k in kids(e) { look(k, roles, depth + 1) }
        }
        if let bar = get(app, kAXMenuBarAttribute) { for (i, k) in kids(bar as! AXUIElement).enumerated() where i > 0 { look(k, [kAXMenuItemRole], 0) } } // меню Apple пропускаем
        if (best?.0 ?? 0) < 100, let w = get(app, kAXFocusedWindowAttribute) { seen = 0; look(w as! AXUIElement, [kAXButtonRole, kAXRadioButtonRole, kAXCheckBoxRole, "AXLink", "AXTab", kAXMenuButtonRole], 0) }
        return best?.1
    }
    @MainActor static func press(_ what: String, in q: String?) async -> String {
        guard AXIsProcessTrusted() else { return needAccess }
        var app = front
        if let q, !q.isEmpty {
            guard let (n, u) = Mac.findApp(q) else { return "Не нашла программу «\(q)»." }
            app = running(u); if app == nil { return "\(n) закрыта. Сначала скажи «открой \(n)»." }
        }
        guard let app, !app.isTerminated else { return "Скажи, в какой программе: например, «в Safari нажми Новая вкладка»." }
        let name = app.localizedName ?? "программе", pid = app.processIdentifier
        guard let hit = await Task.detached(operation: { find(pid, what) }).value else { return "Не нашла «\(what)» в \(name). Назови пункт меню так, как он написан." }
        if risky(hit.title), !confirm("Нажать «\(hit.title)» в \(name)?", "Это действие может быть нельзя отменить.", "Нажать") { return "Хорошо, не нажимаю." }
        app.activate(); try? await Task.sleep(nanoseconds: 250_000_000)
        return AXUIElementPerformAction(hit.el, kAXPressAction as CFString) == .success ? "Нажала «\(hit.title)» в \(name)." : "Не получилось нажать «\(hit.title)»."
    }
    @MainActor static func type(_ text: String) async -> String {
        guard AXIsProcessTrusted() else { return needAccess }
        guard let a = front, !a.isTerminated else { return "Сначала открой программу, в которую печатать." }
        a.activate(); try? await Task.sleep(nanoseconds: 450_000_000)
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == a.processIdentifier else { return "Не получилось переключиться в \(a.localizedName ?? "программу")." }
        Keys.type(text); return "Напечатала в \(a.localizedName ?? "программе")."
    }
    static func confirm(_ t: String, _ d: String, _ ok: String) -> Bool {
        let a = NSAlert(); a.messageText = t; a.informativeText = d; a.addButton(withTitle: "Отмена"); a.addButton(withTitle: ok); NSApp.activate(); return a.runModal() == .alertSecondButtonReturn
    }
    static func running(_ u: URL) -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first { $0.bundleURL?.resolvingSymlinksInPath() == u.resolvingSymlinksInPath() } }
    static func visible() -> [NSRunningApplication] { NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() } }
    static func list() -> String { let n = visible().compactMap(\.localizedName).sorted(); return n.isEmpty ? "Сейчас ничего не открыто." : "Открыто программ: \(n.count). " + n.joined(separator: ", ") + "." }
    static func hide(_ q: String?) -> String {
        guard let q else { visible().forEach { $0.hide() }; return "Спрятала все окна." }
        guard let (n, u) = Mac.findApp(q), let r = running(u) else { return "Программа «\(q)» не открыта." }
        r.hide(); return "Спрятала \(n)."
    }
    static let folders: [(String, FileManager.SearchPathDirectory)] = [("загрузк", .downloadsDirectory), ("документ", .documentDirectory), ("рабоч", .desktopDirectory), ("картин|изображ", .picturesDirectory), ("фильм|видео", .moviesDirectory), ("программ|приложен", .applicationDirectory)]
    static func folder(_ q: String) -> String {
        let low = q.lowercased()
        guard let f = folders.first(where: { groups("^(\($0.0))", low) != nil }), let u = FileManager.default.urls(for: f.1, in: f.1 == .applicationDirectory ? .localDomainMask : .userDomainMask).first else { return "Не знаю папку «\(q)»." }
        return NSWorkspace.shared.open(u) ? "Открываю папку \(FileManager.default.displayName(atPath: u.path))." : "Не получилось открыть папку."
    }
    static func system(_ path: String, _ ok: String) -> String { NSWorkspace.shared.open(URL(fileURLWithPath: path)) ? ok : "Не получилось." }

    // MARK: Telegram. Мия готовит черновик, отправляет всегда человек.
    static let account = "Akhmedov Amiran"
    static func telegramURL(_ to: String?, _ text: String) -> URL? {
        var c = URLComponents(); c.scheme = "tg"
        if let to, let g = groups("^@?([A-Za-z][A-Za-z0-9_]{3,31})$", to) { c.host = "resolve"; c.queryItems = [.init(name: "domain", value: g[1])] + (text.isEmpty ? [] : [.init(name: "text", value: text)]) }
        else { guard !text.isEmpty else { return nil }; c.host = "msg"; c.queryItems = [.init(name: "text", value: text)] }
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B"); return c.url
    }
    static func telegram(_ to: String?, _ text: String) -> String {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "ru.keepcoder.Telegram") else { return "Не нашла Telegram на ноутбуке." }
        guard let u = telegramURL(to, text) else { return Mac.openApp("Telegram") }
        NSWorkspace.shared.open([u], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        if text.isEmpty { return "Открываю чат \(to ?? "")." }
        let who = to.map { $0.hasPrefix("@") ? "Чат \($0) открыт." : "Выбери в списке чат: \($0)." } ?? "Выбери, кому отправить."
        return "Подготовила сообщение. \(who) Проверь, что открыт аккаунт \(account), и отправь сам."
    }

    // MARK: Доступы
    /// Mac сообщает программе о новых доступах только при запуске.
    static func relaunch() {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\"", "sh", "\(getpid())", Bundle.main.bundlePath]
        if (try? p.run()) != nil { NSApp.terminate(nil) }
    }
    enum Access: String, CaseIterable, Identifiable { case ax = "Универсальный доступ", mic = "Микрофон", speech = "Распознавание речи"; var id: String { rawValue }
        var why: String { switch self { case .ax: "Нажимать пункты меню и кнопки, печатать текст"; case .mic: "Слышать тебя после нажатия на микрофон"; case .speech: "Превращать голос в текст" } }
        var on: Bool { switch self { case .ax: AXIsProcessTrusted(); case .mic: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized; case .speech: SFSpeechRecognizer.authorizationStatus() == .authorized } }
        func ask() {
            let pane: String
            switch self {
            case .ax: _ = Keys.trusted(); pane = "Privacy_Accessibility"
            case .mic: if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined { AVCaptureDevice.requestAccess(for: .audio) { _ in }; return }; pane = "Privacy_Microphone"
            case .speech: if SFSpeechRecognizer.authorizationStatus() == .notDetermined { SFSpeechRecognizer.requestAuthorization { _ in }; return }; pane = "Privacy_SpeechRecognition"
            }
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
        }
    }
}
