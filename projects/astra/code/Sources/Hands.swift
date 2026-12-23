import AppKit
import ApplicationServices

/// Руки Мии: подходит к настоящей иконке, кнопке или полю, показывает на них пальцем и печатает на своей клавиатуре.
/// Само нажатие делает программа ровно в тот миг, когда палец касается цели.
enum Hands {
    static weak var roamer: Roamer?
    private static func box(_ f: CGRect) -> NSRect { NSRect(x: f.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - f.maxY, width: f.width, height: f.height) }

    // Рамки приходят от macOS: начало координат слева сверху.
    @MainActor static func tap(_ f: CGRect, low: Bool = false) async {
        guard let r = roamer, r.free, f.width > 0 else { return }
        await withCheckedContinuation { c in r.reach(box(f), low: low) { c.resume() } }
    }
    /// То же для фоновой работы с окнами: ждёт касания, но не дольше семи секунд.
    static func touch(_ f: CGRect) { guard !Thread.isMainThread else { return }; let s = DispatchSemaphore(value: 0); Task { @MainActor in await tap(f); s.signal() }; _ = s.wait(timeout: .now() + 7) }
    static func sit(at f: CGRect) {
        guard !Thread.isMainThread else { return }; let s = DispatchSemaphore(value: 0)
        DispatchQueue.main.async { guard let r = roamer, r.free, f.width > 0 else { s.signal(); return }; r.desk(box(f)) { s.signal() } }; _ = s.wait(timeout: .now() + 5)
    }
    static func done() { DispatchQueue.main.async { roamer?.finish() } }

    /// Печатает по букве. Если человек переключился в другую программу, сразу останавливается: чужой текст никуда не попадёт.
    static func type(_ s: String, in bundle: String) -> Bool {
        let show = DispatchQueue.main.sync { roamer?.free ?? false }, gap = show ? max(0.05, min(0.24, 9 / Double(max(1, s.count)))) : 0.004, t0 = Date(), n0 = Avatar3D.drawn
        for ch in s {
            guard focused() == bundle else { return false }
            // Сначала палец опускается на клавишу, потом появляется буква.
            if show { DispatchQueue.main.async { Avatar3D.key?() }; Thread.sleep(forTimeInterval: min(0.09, gap / 2)); guard focused() == bundle else { return false } }
            Keys.type(String(ch)); Thread.sleep(forTimeInterval: max(0.004, gap * .random(in: 0.7...1.3) - (show ? min(0.09, gap / 2) : 0)))
        }
        if show { let d = Date().timeIntervalSince(t0); note(String(format: "напечатала %d букв за %.1f с, кадров в секунду %.0f", s.count, d, Double(Avatar3D.drawn - n0) / max(0.1, d))) }
        return true
    }
    /// Программа, в которую сейчас уходят нажатия клавиш.
    static func focused() -> String? {
        var v: AnyObject?; guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute as CFString, &v) == .success, let v else { return NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
        var p: pid_t = 0; AXUIElementGetPid(v as! AXUIElement, &p); return NSRunningApplication(processIdentifier: p)?.bundleIdentifier
    }
    static func get(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
    static func frame(_ e: AXUIElement) -> CGRect {
        var p = CGPoint.zero, s = CGSize.zero
        if let v = get(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &p) }; if let v = get(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &s) }; return CGRect(origin: p, size: s)
    }

    // MARK: Dock
    static func dock(_ u: URL) -> (AXUIElement, CGRect)? {
        guard AXIsProcessTrusted(), let d = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let a = AXUIElementCreateApplication(d.processIdentifier); AXUIElementSetMessagingTimeout(a, 1)
        for l in get(a, kAXChildrenAttribute) as? [AXUIElement] ?? [] { for i in get(l, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
            guard let x = get(i, kAXURLAttribute) as? URL, x.resolvingSymlinksInPath().standardizedFileURL.path == u.resolvingSymlinksInPath().standardizedFileURL.path else { continue }
            let f = frame(i), h = NSScreen.screens.first?.frame.height ?? 0; return f.width > 10 && f.midY < h - 8 ? (i, f) : nil
        } }
        return nil
    }
    /// Последние шаги рук, без набранного текста: по ним видно, где Мия остановилась.
    static func note(_ t: String) { let u = FileManager.default.temporaryDirectory.appendingPathComponent("astra-hands.log"), l = "\(Date().formatted(.dateTime.hour().minute().second())) \(t)\n"; if let h = try? FileHandle(forWritingTo: u), (try? h.seekToEnd()).map({ $0 < 60_000 }) == true { h.write(Data(l.utf8)); try? h.close() } else { try? Data(l.utf8).write(to: u) } }
    private static var card: NSPanel?
    /// Открывает программу: через иконку в Dock, а если её там нет, достаёт иконку сама.
    @MainActor static func open(_ q: String) async -> String {
        guard let r = roamer, r.free, let (n, u) = Mac.findApp(q) else { return Mac.openApp(q) }
        func front() -> Bool { NSWorkspace.shared.frontmostApplication?.bundleURL?.resolvingSymlinksInPath().path == u.resolvingSymlinksInPath().path }
        note("\(n): иконка \(dock(u).map { "в Dock \($0.1)" } ?? "своя")")
        if let (item, f) = dock(u) {
            await tap(f, low: true); AXUIElementPerformAction(item, kAXPressAction as CFString)
            for _ in 0..<8 where !front() { try? await Task.sleep(nanoseconds: 150_000_000) }
            if front() { return "Открыла \(n)!" }
        } else {
            let p = r.pocket(76), w = NSPanel(contentRect: p, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false), v = NSImageView(frame: NSRect(origin: .zero, size: p.size))
            v.image = NSWorkspace.shared.icon(forFile: u.path); v.imageScaling = .scaleProportionallyUpOrDown; w.contentView = v; w.isOpaque = false; w.backgroundColor = .clear; w.level = .statusBar; w.ignoresMouseEvents = true; w.isReleasedWhenClosed = false; w.orderFrontRegardless(); card = w
            await withCheckedContinuation { c in r.reach(p, low: false) { c.resume() } }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; w.animator().alphaValue = 0 }) { w.orderOut(nil) }
        }
        let m = Mac.openApp(q); for _ in 0..<30 where !front() { try? await Task.sleep(nanoseconds: 150_000_000) }; return m.hasPrefix("Не ") ? m : "Открыла \(n)!"
    }

    // MARK: Safari
    static let safari = "com.apple.Safari"
    /// Заходит в Safari, открывает новую вкладку и набирает адрес или запрос. false: не вышло, пусть сайт откроется обычным путём.
    @MainActor static func browse(_ text: String) async -> Bool {
        guard let r = roamer, r.free, AXIsProcessTrusted() else { return false }
        _ = await open("Safari"); let ok = await Task.detached { address(text) }.value; r.finish(); return ok
    }
    private static func field() -> AXUIElement? {
        guard focused() == safari, let a = NSRunningApplication.runningApplications(withBundleIdentifier: safari).first, let f = get(AXUIElementCreateApplication(a.processIdentifier), kAXFocusedUIElementAttribute) else { return nil }
        let e = f as! AXUIElement; return get(e, kAXRoleAttribute) as? String == kAXTextFieldRole && (get(e, "AXIdentifier") as? String ?? "").contains("ADDRESS") ? e : nil
    }
    private static func address(_ text: String) -> Bool {
        guard TG.wait(6, { focused() == safari ? true : nil }) != nil else { note("Safari не впереди: \(focused() ?? "-")"); return false }
        // Новая вкладка, чтобы не потерять открытую страницу.
        _ = Keys.press("cmd+t"); guard var f = TG.wait(2.5, field) ?? { _ = Keys.press("cmd+l"); return TG.wait(1.5, field) }() else {
            let a = NSRunningApplication.runningApplications(withBundleIdentifier: safari).first.map { AXUIElementCreateApplication($0.processIdentifier) }, e = a.flatMap { get($0, kAXFocusedUIElementAttribute) }.map { $0 as! AXUIElement }
            note("нет строки адреса: впереди \(focused() ?? "-"), курсор в \(e.flatMap { get($0, kAXRoleAttribute) as? String } ?? "-") \(e.flatMap { get($0, "AXIdentifier") as? String } ?? "-")"); return false }
        touch(frame(f)); sit(at: frame(f)); if let again = field() { f = again } else { _ = Keys.press("cmd+l"); guard let n = TG.wait(1.5, field) else { return false }; f = n }
        note("строка адреса найдена"); guard type(text, in: safari) else { note("печать прервана: \(focused() ?? "-")"); return false }; Thread.sleep(forTimeInterval: 0.25)
        // Safari дописывает адрес сам: убираем лишнее, чтобы открылось ровно то, что просили.
        if let v = get(f, kAXSelectedTextRangeAttribute) { var x = CFRange(); AXValueGetValue(v as! AXValue, .cfRange, &x); if x.length > 0 { _ = Keys.press("backspace"); Thread.sleep(forTimeInterval: 0.2) } }
        guard focused() == safari, (get(f, kAXValueAttribute) as? String)?.lowercased() == text.lowercased() else { note("в строке не то: букв \((get(f, kAXValueAttribute) as? String)?.count ?? -1) вместо \(text.count)"); return false }
        DispatchQueue.main.async { Avatar3D.key?() }; return Keys.press("return")
    }
    static func short(_ s: String) -> String { s.replacingOccurrences(of: "^https?://(www\\.)?", with: "", options: .regularExpression).replacingOccurrences(of: "/$", with: "", options: .regularExpression) }
}
