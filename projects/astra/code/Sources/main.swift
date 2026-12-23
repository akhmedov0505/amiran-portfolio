import SwiftUI
import AppKit
import Carbon.HIToolbox
import Combine
import WebKit
import AVFoundation

extension NSView { var subviewsDeep: [NSView] { subviews + subviews.flatMap(\.subviewsDeep) } }

let args = CommandLine.arguments
if args.contains("--test") { let a = runTests(), b = flowTests() + roamTests(); exit(a && b == 0 ? 0 : 1) }
if let i = args.firstIndex(of: "--render"), args.count > i + 1 { MainActor.assumeIsolated { render(args[i + 1]) }; exit(0) }

if let i = args.firstIndex(of: "--tg-dry") { // только поиск и черновик в «Избранном», ничего не отправляет
    var done = false, code: Int32 = 0
    Thread { print("доступ:", AXIsProcessTrusted())
        do { try TG.prepare(); print("аккаунт верный"); for n in args[(i + 1)...] { let f = try TG.find(n); print(n, "→", f); if f.isEmpty { for x in TG.nodes() where x.role == "AXButton" || x.role == "AXTextField" { print("   ", x.role, x.frame, x.title.count) } } }; TG.clear(); try TG.write("проверка, не отправлять", in: "Избранное", send: false) } catch { print("стоп:", (error as? TG.Fail)?.text ?? "\(error)"); code = 1 }
        done = true }.start()
    while !done { RunLoop.main.run(until: Date() + 0.05) }; exit(code)
}
if let i = args.firstIndex(of: "--plan") { // что модель поняла
    var done = false
    Task {
        let all = await Brain.models(); guard let m = all.first(where: { $0.id.hasPrefix("gemma3") }) ?? all.first(where: { $0.id.hasPrefix("qwen3") }) else { print("нет модели"); done = true; return }
        for q in args[(i + 1)...] {
            let t = Date(); var r = "обычный разбор"
            if let p = Plan.quick(q) { r = "сразу \(p)" } else if Plan.maybe(q) { let p = await Plan.ask(q, model: m); r = "модель \(p)" }
            print(q, "→", r, String(format: "%.1f с", Date().timeIntervalSince(t)))
        }
        done = true
    }
    while !done { RunLoop.main.run(until: Date() + 0.05) }; exit(0)
}
if let i = args.firstIndex(of: "--ask") { // проверка ответов без окон и звука, на временной памяти
    let m = AppModel(); m.s.speak = false
    let start = Date(); var sent = false, quiet = Date()
    while Date().timeIntervalSince(start) < 75 {
        RunLoop.main.run(until: Date() + 0.2)
        if !sent, Date().timeIntervalSince(start) > 2 { sent = true; for q in args[(i + 1)...] { m.send(q) } }
        if m.busy || !sent { quiet = Date() } else if Date().timeIntervalSince(quiet) > 3 { break }
    }
    m.s.messages.forEach { print($0.mine ? "Я:" : "\(m.s.name):", $0.text) }
    print("образ: \(m.s.persona), напоминаний: \(m.s.reminders.count), заметок: \(m.s.notes.count), \(Int(Date().timeIntervalSince(start))) с")
    try? FileManager.default.removeItem(at: Disk.url); exit(0)
}

/// Перетаскивание персонажа мышью, клик открывает чат, правая кнопка показывает меню.
final class PetView: NSHostingView<CompanionView> {
    var click: () -> Void = {}, onDrag: () -> Void = {}, onDrop: () -> Void = {}, makeMenu: () -> NSMenu = { NSMenu() }
    private var start = NSPoint.zero, origin = NSPoint.zero, moved = false
    override func hitTest(_ p: NSPoint) -> NSView? { frame.contains(p) ? self : nil }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func mouseDown(with e: NSEvent) { start = NSEvent.mouseLocation; origin = window!.frame.origin; moved = false }
    override func mouseDragged(with e: NSEvent) { let p = NSEvent.mouseLocation; if hypot(p.x - start.x, p.y - start.y) > 3, !moved { moved = true; onDrag() }; if moved { window!.setFrameOrigin(.init(x: origin.x + p.x - start.x, y: origin.y + p.y - start.y)) } }
    override func mouseUp(with e: NSEvent) { if moved { UserDefaults.standard.set(NSStringFromPoint(window!.frame.origin), forKey: "pet"); onDrop() } else { click() } }
    override func rightMouseDown(with e: NSEvent) { NSMenu.popUpContextMenu(makeMenu(), with: e, for: self) }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let m = AppModel()
    var pet: NSPanel!, win: NSWindow!, item: NSStatusItem!, hots: [EventHotKeyRef] = [], keyed: [UInt32: (UUID, UUID)] = [:], codes: [UInt32: UInt16] = [:], desk: WidgetDesk!, roamer: Roamer!
    func applicationDidFinishLaunching(_ n: Notification) {
        let mb = NSMenu(), a = NSMenuItem(), e = NSMenuItem(); mb.addItem(a); mb.addItem(e)
        let am = NSMenu(); am.addItem(withTitle: "Завершить Астру", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); a.submenu = am
        let em = NSMenu(title: "Правка"); em.addItem(withTitle: "Вырезать", action: #selector(NSText.cut(_:)), keyEquivalent: "x"); em.addItem(withTitle: "Скопировать", action: #selector(NSText.copy(_:)), keyEquivalent: "c"); em.addItem(withTitle: "Вставить", action: #selector(NSText.paste(_:)), keyEquivalent: "v"); em.addItem(withTitle: "Выбрать всё", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"); e.submenu = em
        NSApp.mainMenu = mb

        let vis = NSScreen.main?.visibleFrame ?? .init(x: 0, y: 0, width: 1200, height: 800), size = NSSize(width: 460, height: 520)
        pet = PetPanel(contentRect: .init(origin: .init(x: vis.maxX - size.width - 10, y: vis.minY + 4), size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        pet.title = "Персонаж"; pet.isOpaque = false; pet.backgroundColor = .clear; pet.hasShadow = false; pet.level = .statusBar; pet.hidesOnDeactivate = false; pet.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if let s = UserDefaults.standard.string(forKey: "pet") { let o = NSPointFromString(s); if NSScreen.screens.contains(where: { $0.frame.intersects(NSRect(origin: o, size: size).insetBy(dx: 80, dy: 80)) }) { pet.setFrameOrigin(o) } }
        let v = PetView(rootView: CompanionView(m: m, look: { [weak self] in
            guard let f = self?.pet?.frame else { return .zero }
            let p = NSEvent.mouseLocation, dx = p.x - f.midX, dy = f.minY + 160 - p.y, d = max(1, hypot(dx, dy)), k = min(1, d / 200)
            return .init(x: dx / d * k, y: dy / d * k) }))
        v.sizingOptions = []; v.click = { [weak self] in self?.openChat() }; v.makeMenu = { [weak self] in self?.menu() ?? NSMenu() }
        pet.contentView = v; pet.orderFrontRegardless()
        roamer = Roamer(m, pet); Hands.roamer = roamer; v.onDrag = { [weak self] in self?.roamer.grabbed() }; v.onDrop = { [weak self] in self?.roamer.dropped() }

        win = NSWindow(contentRect: .init(x: 0, y: 0, width: 1080, height: 720), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        win.title = "Астра"; win.titleVisibility = .hidden; win.titlebarAppearsTransparent = true; win.isReleasedWhenClosed = false
        win.contentView = NSHostingView(rootView: MainView(m: m, onPet: { [weak self] in self?.toggle() })); win.center(); win.setFrameAutosaveName("main2")

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength); item.button?.title = "✦"
        let d = NSMenu(); d.delegate = self; item.menu = d
        // Прозрачные места вокруг персонажа не должны перехватывать мышь.
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, NSEvent.pressedMouseButtons == 0 else { return }
            let ignore = !self.roamer.grab.contains(NSEvent.mouseLocation)
            if self.pet.ignoresMouseEvents != ignore { self.pet.ignoresMouseEvents = ignore }
        }
        Apps.watch(); desk = WidgetDesk(m); m.onFlows = { [weak self] in self?.bindKeys() }; installKeys(); bindKeys(); openChat()
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: win, queue: .main) { [weak self] _ in self?.m.recording = nil }
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] e in
            guard let self, self.m.recording != nil else { return e }
            if e.type == .keyDown { if !e.isARepeat { self.m.record(e.keyCode, e.modifierFlags) }; return nil }
            DispatchQueue.main.async { [id = self.m.recording] in if self.m.recording == id, !self.win.isKeyWindow { self.m.recording = nil } }; return e
        }
        if m.s.messages.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.m.answer("Приветик! Я \(self.m.s.name). Теперь я живу на твоём ноутбуке!") } } else { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { let k = Soul.hello(Calendar.current.component(.hour, from: Date())); if Soul.isMia(self.m.s), self.m.bubble.isEmpty { self.m.show(Soul.say(k, self.m.s, else: "")) } } }
    }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows f: Bool) -> Bool { openChat(); return true }
    @objc func openChat() { m.touch(); win.makeKeyAndOrderFront(nil); NSApp.activate() }
    @objc func talk() { m.mic() }
    @objc func dance() { m.dance() }
    @objc func roam() { m.s.roam.toggle() }
    @objc func sit() { roamer.sitOnWindow() }
    @objc func quiet() { m.speaker.stop() }
    @objc func toggle() { pet.isVisible ? pet.orderOut(nil) : pet.orderFrontRegardless(); m.petVisible = pet.isVisible }
    func applicationWillTerminate(_ n: Notification) { Disk.save(m.s) }
    @objc func look(_ i: NSMenuItem) { m.become(Persona.by(i.representedObject as? String ?? "")) }
    func menu() -> NSMenu { let x = NSMenu(); fill(x); return x }
    func fill(_ x: NSMenu) {
        x.removeAllItems()
        func add(_ t: String, _ s: Selector) { x.addItem(withTitle: t, action: s, keyEquivalent: "").target = self }
        add("Открыть чат", #selector(openChat)); add("Говорить (⌃⌥A)", #selector(talk)); add("Станцевать", #selector(dance)); add("Замолчать", #selector(quiet))
        if m.persona.is3D { if m.s.roam { add("Сесть на окно", #selector(sit)) }; add("Гулять самой", #selector(roam)); x.items.last?.state = m.s.roam ? .on : .off }
        let p = NSMenuItem(title: "Превратиться", action: nil, keyEquivalent: ""), sub = NSMenu()
        for q in Persona.all { let i = NSMenuItem(title: q.title, action: #selector(look(_:)), keyEquivalent: ""); i.target = self; i.representedObject = q.id; i.state = q.id == m.s.persona ? .on : .off; sub.addItem(i) }
        p.submenu = sub; x.addItem(p); x.addItem(.separator())
        add(pet.isVisible ? "Спрятать персонажа" : "Показать персонажа", #selector(toggle))
        x.addItem(withTitle: "Завершить", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
    }
    func installKeys() {
        var t = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, e, _ in
            var id = EventHotKeyID(); GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let n = id.id; DispatchQueue.main.async { (NSApp.delegate as? AppDelegate)?.pressed(n) }; return noErr }, 1, &t, nil, nil)
    }
    func pressed(_ n: UInt32) { if n == 1 { talk() } else if let k = keyed[n], let f = m.s.flows.first(where: { $0.id == k.0 }) { UserDefaults.standard.set("клавиша \(codes[n] ?? 0), \(Date().formatted(.iso8601))", forKey: "lastHotkey"); m.show("⌨️ \(f.name)"); m.run(f, from: k.1) } }
    static func register(_ k: UInt16, _ mods: NSEvent.ModifierFlags, _ id: UInt32) -> EventHotKeyRef? {
        var c = 0; if mods.contains(.command) { c |= cmdKey }; if mods.contains(.option) { c |= optionKey }; if mods.contains(.control) { c |= controlKey }; if mods.contains(.shift) { c |= shiftKey }
        var r: EventHotKeyRef?; return RegisterEventHotKey(UInt32(k), UInt32(c), EventHotKeyID(signature: 0x41535452, id: id), GetApplicationEventTarget(), 0, &r) == noErr ? r : nil
    }
    func bindKeys() {
        hots.forEach { UnregisterEventHotKey($0) }; hots = []; keyed = [:]; codes = [:]
        if m.recording != nil { return } // пока записываем клавишу, старые сочетания молчат
        if let r = Self.register(UInt16(kVK_ANSI_A), [.control, .option], 1) { hots.append(r) }
        var n: UInt32 = 2, busy: Set<UUID> = [], used: Set<String> = ["0-\(NSEvent.ModifierFlags([.control, .option]).rawValue)"]
        for f in m.s.flows where f.on { for x in f.nodes where x.kind == .hotkey && Keys.problem(x.value) == nil {
            guard let (k, md) = Keys.parse(x.value) else { continue }
            var good = false
            for c in Keys.places(x.value.trimmingCharacters(in: .whitespaces), k) where used.insert("\(c)-\(md.rawValue)").inserted {
                guard let r = Self.register(c, md, n) else { continue }
                hots.append(r); keyed[n] = (f.id, x.id); codes[n] = c; n += 1; good = true
            }
            if !good { busy.insert(x.id) }
        } }
        if m.keyBusy != busy { DispatchQueue.main.async { self.m.keyBusy = busy } }
    }
}
extension AppDelegate: NSMenuDelegate { func menuNeedsUpdate(_ x: NSMenu) { fill(x) } }

/// Проверка голоса без звука вслух: высота, длина и громкость готовой речи.
func voiceTest(_ dir: String) -> Int32 {
    var bad: Int32 = 0
    for (name, pitch, rate) in [("исходный", 1.0, 0.5)] + VoiceStyle.all.map { ($0.title, $0.pitch, $0.rate) } + [("Джарвис", 0.7, 0.48)] {
        let s = AVSpeechSynthesizer(); var bufs: [AVAudioPCMBuffer] = [], done = false, end = Date() + 12
        s.write(Speaker.utterance("Привет! Я Мия. Что будем делать сегодня? Могу включить музыку или просто поболтать!", voice: "", pitch: pitch)) { if let p = $0 as? AVAudioPCMBuffer { if p.frameLength == 0 { done = true } else { bufs.append(p) } } }
        while !done, Date() < end { RunLoop.main.run(until: Date() + 0.02) }
        guard let f = bufs.first else { print("✗", name, "нет звука"); bad = 1; continue }
        let c = Speaker.Chain(f.format.sampleRate, pitch: Speaker.timbre(pitch), speed: Speaker.speed(rate)); end = Date()
        do {
            try c.engine.enableManualRenderingMode(.offline, format: c.format, maximumFrameCount: 4096); try c.engine.start(); c.player.play()
            var n = 0; for b in bufs { if let q = c.prepared(b) { n += Int(q.frameLength); c.player.scheduleBuffer(q, completionHandler: nil) } }
            let want = Int(Double(n) / Speaker.speed(rate)), out = AVAudioPCMBuffer(pcmFormat: c.format, frameCapacity: 4096)!; var all: [Float] = []
            while all.count < want { guard try c.engine.renderOffline(4096, to: out) == .success, out.frameLength > 0 else { break }; all += UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength)) }
            let sr = c.format.sampleRate, win = Int(sr * 0.04); var tones: [Double] = []
            for a in stride(from: 0, to: all.count - 2 * win, by: win) {
                var e: Float = 0; for k in 0..<win { e += all[a + k] * all[a + k] }; if e / Float(win) < 0.002 { continue }
                var best = 0.0, lag = 0; for l in Int(sr / 450)...Int(sr / 80) { var x: Float = 0, y: Float = 0; for k in stride(from: 0, to: win, by: 2) { x += all[a + k] * all[a + k + l]; y += all[a + k + l] * all[a + k + l] }; let r = Double(x * 2 / max(1e-6, (e * y * 2).squareRoot())); if r > best + 0.02 { best = r; lag = l } }
                if best > 0.8 { tones.append(sr / Double(lag)) } }
            let peak = all.map(abs).max() ?? 0, tone = tones.sorted()[safe: tones.count / 2] ?? 0; if peak < 0.1 || peak > 1 { bad = 1 }
            print(name, "высота \(Int(tone)) Гц, длина \(String(format: "%.1f", Double(all.count) / sr)) с, пик \(String(format: "%.2f", peak))")
            let file = try AVAudioFile(forWriting: URL(fileURLWithPath: "\(dir)/voice-\(name).wav"), settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sr, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16]); let b = AVAudioPCMBuffer(pcmFormat: c.format, frameCapacity: UInt32(all.count))!; b.frameLength = UInt32(all.count); all.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: all.count) }; try file.write(from: b)
        } catch { print("✗", name, error); bad = 1 }
    }
    Speaker.volume = 0; let sp = Speaker(); var log: [(Bool, Date)] = []; sp.onChange = { log.append(($0, Date())) }
    func wait(_ s: Double, _ c: () -> Bool) { let e = Date() + s; while !c(), Date() < e { RunLoop.main.run(until: Date() + 0.02) } }
    let t = Date(); sp.say("Привет! Чем займёмся сегодня?", voice: "", pitch: 1.2, rate: 0.52); wait(10) { log.count == 2 }
    if log.map(\.0) == [true, false] { print(String(format: "✓ заговорила через %.2f с, закончила сама через %.1f с", log[0].1.timeIntervalSince(t), log[1].1.timeIntervalSince(t))) } else { print("✗ воспроизведение", log); bad = 1 }
    log = []; sp.say("Длинная фраза, которую сейчас перебьют на полуслове другой фразой.", voice: "", pitch: 1.2, rate: 0.52); wait(5) { log.count == 1 }; sp.say("Новая.", voice: "", pitch: 1.2, rate: 0.52); wait(6) { log.count == 4 }
    if log.map(\.0) == [true, false, true, false] { print("✓ новая фраза перебивает старую") } else { print("✗ перебивание", log.map(\.0)); bad = 1 }
    return bad
}
extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

@MainActor func render(_ path: String) {
    if path.hasSuffix("icon.png") {
        let i = Canvas { g, s in var g = g; g.scaleBy(x: 1.45, y: 1.45); g.translateBy(x: -s.width * 0.155, y: -s.height * 0.02); Figure(persona: "astra", mood: .idle, t: 1.3, look: .zero).draw(g, CGSize(width: s.width, height: s.height * 1.3)) }
            .frame(width: 824, height: 824).background(LinearGradient(colors: [Color(red: 0.55, green: 0.8, blue: 1), Color(red: 0.8, green: 0.68, blue: 1)], startPoint: .top, endPoint: .bottom)).clipShape(RoundedRectangle(cornerRadius: 186)).padding(100)
        if let c = ImageRenderer(content: i).cgImage { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path)) }
        return
    }
    let moods: [Mood] = [.idle, .talking, .thinking, .dancing, .listening, .sleeping]
    let v = VStack(spacing: 0) { ForEach(Persona.all) { p in HStack(spacing: 0) { ForEach(0..<6, id: \.self) { i in Canvas { g, s in Figure(persona: p.id, mood: moods[i], t: 1.3, look: .init(x: 0.4, y: 0.1)).draw(g, s) }.frame(width: 200, height: 270) } } } }.background(Color(red: 0.2, green: 0.2, blue: 0.32))
    if let c = ImageRenderer(content: v).cgImage { try? NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path)) }
}

func runTests() -> Bool {
    var cal = Calendar.current; cal.timeZone = .current
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 15, minute: 0))!
    func at(_ d: Int, _ h: Int, _ mi: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: mi))! }
    let cases: [(String, Action?)] = [
        ("Астра, открой телеграм", .openApp("телеграм")), ("открой ютуб", .openSite("https://www.youtube.com")), ("Открой ютуб и найди lofi", .youtube("lofi")),
        ("открой example.com", .openSite("example.com")), ("закрой Safari", .closeApp("Safari")), ("громкость 30", .volume(30)), ("сделай громче", .volumeBy(15)), ("выключи звук", .volume(0)),
        ("включи музыку", .music("play")), ("следующий трек", .music("next")), ("выключи музыку", .music("pause")), ("таймер на 5 минут", .remind("Таймер закончился!", now + 300)),
        ("напомни через 10 минут позвонить маме", .remind("позвонить маме", now + 600)), ("напомни через полчаса поесть", .remind("поесть", now + 1800)),
        ("напомни в 19:30 сделать уроки", .remind("сделать уроки", at(22, 19, 30))), ("напомни завтра в 8 утра про школу", .remind("школу", at(23, 8, 0))), ("напомни позвонить в 9 утра", .remind("позвонить", at(23, 9, 0))),
        ("запиши купить молоко", .note("купить молоко")), ("погода", .weather(nil)), ("какая погода в Москве", .weather("Москве")), ("найди файл презентация", .findFile("презентация")), ("найди рецепт блинов", .search("рецепт блинов")),
        ("который час", .time), ("станцуй", .dance), ("Привет, как дела?", nil), ("почему небо голубое", nil), ("пожалуйста, открой калькулятор", .openApp("калькулятор")),
        ("напиши в телеграм @durov привет, как дела", .telegram("@durov", "привет, как дела")), ("напиши в телеграм Маме: я скоро буду", .telegram("Маме", "я скоро буду")), ("отправь сообщение в телеграм я дома", .telegram(nil, "я дома")), ("напиши @durov привет", .telegram("@durov", "привет")), ("открой чат @durov", .telegram("@durov", "")),
        ("в Safari нажми Новая вкладка", .press("Новая вкладка", "Safari")), ("нажми Сохранить в Word", .press("Сохранить", "Word")), ("нажми кнопку Готово", .press("Готово", nil)), ("напечатай привет мир", .type("привет мир")), ("сверни всё", .hide(nil)), ("спрячь телеграм", .hide("телеграм")),
        ("надень наушники", .wear("phones", true)), ("надень платье", .wear("dress", true)), ("надень тёмные очки", .wear("shades", true)), ("надень вязаную шапку", .wear("beanie", true)), ("сними рюкзак", .wear("pack", false)), ("покрась платье в розовый", .dye("pink")), ("надень кошачьи ушки", .wear("ears", true)), ("сними шапку", .wear("santa", false)), ("сними всё", .undress), ("покрась куртку в красный", .dye("red")), ("включи снег", .snow(true)), ("выключи снег", .snow(false)), ("ты молодец", .praise), ("режим код", .mode("code")), ("включи режим «Задача»", .mode("task")), ("кто такой Гагарин?", .wiki("Гагарин")), ("что такое чёрная дыра", .wiki("чёрная дыра")), ("расскажи о себе", nil), ("надень хвостик", .wear("tail", true)), ("что открыто", .apps), ("открой загрузки", .folder("загрузки")), ("открой папку документы", .folder("документы")), ("сделай скриншот", .screenshot), ("заблокируй экран", .screensaver), ("переключись на хром", .openApp("хром")), ("напиши сочинение про осень", nil), ("открой фото", .openApp("фото"))]
    var bad = 0
    for (q, want) in cases { let got = Parser.parse(Parser.clean(q, name: "Астра"), now: now); if got != want { bad += 1; print("✗", q, "→", got as Any, "ждали", want as Any) } }
    for (q, want) in [("телеграм", "Telegram"), ("калькулятор", "Calculator"), ("хром", "Google Chrome"), ("заметки", "Notes"), ("сафари", "Safari"), ("фотошоп", "Adobe Photoshop 2026"), ("блендер", "Blender")] {
        let u = Mac.findApp(q)?.1.deletingPathExtension().lastPathComponent; if u != want { bad += 1; print("✗ программа", q, "→", u ?? "нет") } }
    if Mac.findApp("абракадабра") != nil { bad += 1; print("✗ нашлась несуществующая программа") }
    print("проверок: \(cases.count + 8), ошибок: \(bad)"); return bad == 0
}

func flowTests() -> Int {
    var bad = 0; func ok(_ c: Bool, _ t: String) { if !c { bad += 1; print("✗", t) } }
    let plans: [(String, [Deed]?)] = [("Открой Telegram и напиши маме и Диме, что я задержусь на полчаса", [.command("Открой Telegram"), .message(["маме", "Диме"], "Я задержусь на полчаса")]),
        ("напиши Эдуарду: тренировка в пять, не опаздывай", [.message(["Эдуарду"], "Тренировка в пять, не опаздывай")]), ("скажи Саше, Умару и Камрону что игры не будет, а потом закрой Safari", [.message(["Саше", "Умару", "Камрону"], "Игры не будет"), .command("закрой Safari")]),
        ("напиши в телеграм Никите Кудрявцеву, что я дома и жду его", [.message(["Никите Кудрявцеву"], "Я дома и жду его")]), ("включи музыку, сделай громкость 30 и открой ютуб", [.command("включи музыку"), .command("сделай громкость 30"), .command("открой ютуб")]),
        ("предупреди маму и папу что я останусь у друга, и включи музыку", [.message(["маму", "папу"], "Я останусь у друга"), .command("включи музыку")]), ("запиши купить хлеб и скажи который час", [.command("запиши купить хлеб"), .command("который час")]), ("скажи мне, что такое небо", nil), ("открой Safari", nil), ("напиши сочинение про осень", nil), ("как дела", nil), ("попроси Диму купить хлеб", nil)]
    for (q, want) in plans { let got = Plan.quick(q); ok(got == want, "\(q) → \(String(describing: got))") }
    ok(TG.matches("маме", "Мамочка 💕") && TG.matches("папочке", "Папочка") && TG.matches("Диме", "Дима К.") && TG.matches("Никите Кудрявцеву", "Никита Кудрявцев") && !TG.matches("Диме", "Мадина") && !TG.matches("Саше", "Самир"), "имена в разных падежах")
    ok(Plan.check(#"{"steps":[{"do":"message","to":["Диму","Олег"],"text":"Купи хлеб"},{"do":"command","text":"громкость 3:00"}]}"#, source: "попроси Диму купить хлеб и громкость 30") == [.message(["Диму"], "Купи хлеб")], "лишнее от модели отброшено")
    ok(Apps.telegramURL("@durov", "а+б & в?")?.absoluteString.contains("domain=durov&text=%D0%B0%2B%D0%B1%20%26%20") == true, "ссылка Telegram: \(Apps.telegramURL("@durov", "а+б & в?")?.absoluteString ?? "-")")
    ok(Apps.telegramURL("Маме", "привет")?.host == "msg" && Apps.telegramURL(nil, "") == nil, "Telegram без ника")
    for t in ["Удалить…", "Move to Trash", "Отправить", "Quit Safari", "Log Out", "Оплатить"] { ok(Apps.risky(t), "опасное: \(t)") }; for t in ["Новая вкладка", "Копировать", "Save", "Новое окно"] { ok(!Apps.risky(t), "обычное: \(t)") }
    ok(Apps.score("Новая вкладка", "новая вкладка") == 100 && Apps.score("Сохранить как…", "сохранить") > 40 && Apps.score("Файл", "вкладка") == 0, "поиск по меню")
    func trace(_ f: Flow, _ pick: @escaping (Node) -> Int = { _ in 0 }) -> [String] {
        var out: [String] = [], done = false
        Task { @MainActor in await Runner().run(f, from: Runner.starts(f)) { n in out.append(n.value.isEmpty ? n.kind.rawValue : n.value); return pick(n) }; done = true }
        while !done { RunLoop.main.run(until: Date() + 0.01) }; return out
    }
    let n = Templates.n
    let cond = Flow("t", [n(.phrase, "т"), n(.ifApp, "X"), n(.say, "да"), n(.say, "нет")], [(0, 0, 1), (1, 0, 2), (1, 1, 3)])
    ok(trace(cond) == ["т", "X", "да"], "ветка Истина"); ok(trace(cond) { $0.kind == .ifApp ? 1 : 0 } == ["т", "X", "нет"], "ветка Ложь")
    ok(trace(Flow("t", [n(.phrase, "т"), n(.loop, "3"), n(.say, "a"), n(.say, "b")], [(0, 0, 1), (1, 0, 2), (1, 1, 3)])) == ["т", "3", "a", "a", "a", "b"], "цикл")
    ok(!cond.canLink(cond.nodes[2].id, cond.nodes[1].id), "запрет круга"); ok(!cond.canLink(cond.nodes[2].id, cond.nodes[0].id), "связь в триггер")
    ok(Templates.study.matches("ПОРА УЧИТЬСЯ") && !Templates.study.matches("пора спать"), "фразы через |")
    for t in Templates.all { let f = t.0; for (i, a) in f.nodes.enumerated() { for b in f.nodes[(i + 1)...] { ok(abs(a.x - b.x) >= 172 || abs(a.y - b.y) >= 62, "накладка блоков: \(f.name)") } } }
    ok(Keys.parse("Alt+Y")?.0 == 16 && Keys.parse("⌘⇧T")?.1 == [.command, .shift] && Keys.parse("Alt+Ы")?.0 == 1 && Keys.parse("Alt+☃") == nil, "разбор клавиш")
    ok(Keys.name(50, []) == "Ё" && Keys.problem("Ё") == nil && Keys.problem("]") != nil && Keys.problem("Alt+]") == nil && Keys.problem("Y") != nil && Keys.problem("F5") == nil, "одиночная Ё разрешена, буквы нет")
    for k in Set(Keys.codes.values) { ok(Keys.name(k, [.option]).flatMap { Keys.parse($0) }.map { $0.0 == k && $0.1 == .option } == true, "запись клавиши \(k)") }
    let r1 = AppDelegate.register(50, [], 900), r2 = AppDelegate.register(16, .option, 901); ok(r1 != nil && r2 != nil, "система приняла Ё и Alt+Y вместе"); ok(Keys.places("Ё", 50) == [50, 10, 42] && Keys.places("Alt+Y", 16) == [16], "оба места Ё"); [r1, r2].forEach { if let r = $0 { UnregisterEventHotKey(r) } }
    let two = Flow("t", [n(.hotkey, "Alt+Y"), n(.phrase, "раз"), n(.hotkey, "Ё"), n(.phrase, "два"), n(.phrase, "пусто"), n(.say, "a"), n(.say, "b")], [(0, 0, 5), (1, 0, 5), (2, 0, 6), (3, 0, 6)])
    ok(trace(two) == ["Alt+Y", "a", "Ё", "b"], "«Запустить» выполняет обе цепочки"); ok(two.phrase("два") == two.nodes[3].id && two.phrase("пусто") == nil, "вторая фраза и фраза без линии")
    let old = "{\"messages\":[],\"name\":\"Стелла\",\"commands\":[{\"id\":\"\(UUID())\",\"phrase\":\"старая\",\"steps\":[{\"id\":\"\(UUID())\",\"kind\":\"Сказать\",\"value\":\"ой\"}]}]}"
    let st = try? JSONDecoder().decode(SavedState.self, from: Data(old.utf8)); ok(st?.name == "Стелла" && st?.flows.last?.nodes.count == 2 && st?.flows.last?.matches("старая") == true, "перенос старых данных")
    let back = (try? JSONEncoder().encode(SavedState())).flatMap { try? JSONDecoder().decode(SavedState.self, from: $0) }; ok(back?.flows == Templates.starter, "сохранение и чтение")
    print("проверок блоков: ошибок \(bad)"); return bad
}

let app = NSApplication.shared
if let i = args.firstIndex(of: "--voice") { exit(voiceTest(args[i + 1])) }
if let i = args.firstIndex(of: "--install") { print(PetFiles.install(URL(fileURLWithPath: args[i + 1])) ?? "модель принята"); exit(0) }
if let i = args.firstIndex(of: "--still") { app.setActivationPolicy(.accessory); exit(StillShooter.run(args[i + 1], model: args.count > i + 2 ? args[i + 2] : "vrm") ? 0 : 1) }
if let i = args.firstIndex(of: "--shots") { // снимки окон без показа на экране
    app.setActivationPolicy(.accessory); let m = AppModel(), dir = args[i + 1]; m.s.speak = false
    m.s.notes = [Note(text: "Купить молоко")]; m.s.tasks = [TaskItem(text: "Сделать уроки"), TaskItem(text: "Погулять", done: true)]; m.s.reminders = [Reminder(text: "Позвонить маме", date: Date() + 3600, daily: true)]
    m.s.messages = [ChatMessage(mine: true, text: "Какая погода?"), ChatMessage(mine: false, text: "Ташкент: -7°, ясно. Сегодня от -7° до -2°.")]; m.flowID = m.s.flows[0].id
    m.addFlow(Templates.fresh(Templates.all[3].0)); m.refreshWeather(); m.refreshRates()
    let v = NSHostingView(rootView: MainView(m: m)); let w = NSWindow(contentRect: .init(x: -5000, y: -5000, width: 1080, height: 720), styleMask: [.borderless], backing: .buffered, defer: false); w.contentView = v; w.orderBack(nil)
    for t in 0..<5 { m.tab = t; if t == 2 { m.palette = true; m.nodeID = m.s.flows.last!.nodes[1].id }; RunLoop.main.run(until: Date() + (t == 0 ? 3 : 1)); if let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/tab\(t).png")) } }
    exit(0)
}
if let i = args.firstIndex(of: "--roam") { // живая проверка посадки на окно, на временной памяти
    app.setActivationPolicy(.accessory); let m = AppModel(); m.s.speak = false; m.s.persona = args.last.flatMap { Persona.styles[$0] == nil ? nil : $0 } ?? "vrm"; m.bubble = ""
    let v = NSScreen.main!.visibleFrame, p = PetPanel(contentRect: .init(x: v.maxX - 480, y: v.minY, width: 460, height: 520), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.isOpaque = false; p.backgroundColor = .clear; p.level = .statusBar; let h = NSHostingView(rootView: CompanionView(m: m, look: { .zero })); h.sizingOptions = []; p.contentView = h; p.orderFrontRegardless()
    let w = NSWindow(contentRect: .init(x: v.midX - 250, y: v.minY + 120, width: 500, height: 260), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.title = "Проверка прогулки"; w.level = .normal; w.orderFrontRegardless()
    let r = Roamer(m, p); var bad = 0
    func wait(_ s: Double, _ c: () -> Bool) -> Bool { let e = Date() + s; while !c(), Date() < e { RunLoop.main.run(until: Date() + 0.03) }; return c() }
    func ok(_ c: Bool, _ t: String) { print(c ? "✓" : "✗", t); if !c { bad += 1 } }
    func shot(_ n: String) { RunLoop.main.run(until: Date() + 0.9); (h.subviewsDeep.first { $0 is WKWebView } as? WKWebView)?.takeSnapshot(with: nil) { i, _ in if let d = i?.tiffRepresentation { try? NSBitmapImageRep(data: d)?.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(args[i0 + 1])/roam-\(n).png")) } }; RunLoop.main.run(until: Date() + 0.3) }
    let i0 = i
    ok(wait(15) { m.geom[2] > 0 }, "модель загрузилась, размеры \(m.geom)")
    let me = Perch.onScreen().first { $0.id == w.windowNumber }; ok(me != nil, "окно видно в списке"); Perch.testing = w.windowNumber
    r.sitOnWindow(); ok(wait(12) { r.sitting }, "села на окно")
    let full = CGFloat(370), pose = { Pose.edge.first { $0.id == m.act } }
    let gap = { () -> CGFloat in guard let q = pose() else { return 999 }; return abs(p.frame.minY + (q.seat ? m.geom[1] : m.geom[0]) * full * m.shrink - w.frame.maxY) }
    ok(gap() < 2, "поза «\(m.act)» ровно на краю")
    w.setFrameOrigin(.init(x: w.frame.minX + 90, y: w.frame.minY + 40)); let dx = p.frame.midX; ok(wait(2) { gap() < 2 && abs(p.frame.midX - dx - 90) < 2 }, "едет вместе с окном")
    let top = NSScreen.main!.frame.maxY; w.setFrameOrigin(.init(x: w.frame.minX, y: top - 115 - w.frame.height)); ok(wait(5) { r.sitting && gap() < 2 && m.shrink < 1 }, "мало места сверху: стала меньше (\(String(format: "%.2f", m.shrink))), поза «\(m.act)», край не потеряла")
    w.setFrame(v, display: true); ok(wait(5) { if case .floor = r.place { return true }; return false }, "окно развернули на весь экран: спустилась, а не села внутри")
    r.lounge(); ok(Pose.floor.contains { $0.id == m.act }, "отдыхает внизу: «\(m.act)»")
    w.setFrame(.init(x: v.midX - 250, y: v.minY + 120, width: 500, height: 260), display: true); _ = wait(3) { Perch.onScreen().first.map { abs($0.rect.width - 500) < 2 } ?? false }; r.sitOnWindow(); var hops: [String] = [], was = ""; let t0 = Date(); ok(wait(14) { if m.act != was { was = m.act; hops.append(String(format: "%.1f:%@", Date().timeIntervalSince(t0), was)) }; return r.sitting && gap() < 2 }, "снова села на край: «\(m.act)» (\(hops.joined(separator: " ")))")
    w.orderOut(nil); ok(wait(4) { if case .floor = r.place { return m.act == "stand" }; return false }, "спрыгнула, когда окно закрыли"); ok(abs(p.frame.minY + m.geom[0] * 370 - v.minY) < 2, "стоит на полу"); shot("stand")
    exit(bad == 0 ? 0 : 1)
}
if let i = args.firstIndex(of: "--hands") { // попадает ли палец в цель; ничего чужого не нажимает
    app.setActivationPolicy(.accessory); let m = AppModel(); m.s.speak = false; m.s.persona = Persona.styles[args.last ?? ""] == nil ? "vrm" : args.last!; m.bubble = ""; m.s.roam = false
    let v = NSScreen.main!.visibleFrame, a = NSScreen.main!.frame, p = PetPanel(contentRect: .init(x: v.maxX - 480, y: v.minY, width: 460, height: 520), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.isOpaque = false; p.backgroundColor = .clear; p.level = .statusBar; p.ignoresMouseEvents = true; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; let h = NSHostingView(rootView: CompanionView(m: m, look: { .zero })); h.sizingOptions = []; p.contentView = h; p.orderFrontRegardless(); let dir = args[i + 1]
    let r = Roamer(m, p); Hands.roamer = r; var bad = 0
    func wait(_ s: Double, _ c: () -> Bool) -> Bool { let e = Date() + s; while !c(), Date() < e { RunLoop.main.run(until: Date() + 0.01) }; return c() }
    func ok(_ c: Bool, _ t: String) { print(c ? "✓" : "✗", t); if !c { bad += 1 } }
    func shot(_ n: String) { var got = false; (h.subviewsDeep.first { $0 is WKWebView } as? WKWebView)?.takeSnapshot(with: nil) { i, _ in if let d = i?.tiffRepresentation { try? NSBitmapImageRep(data: d)?.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/hands-\(n).png")) }; got = true }; _ = wait(3) { got } }
    ok(wait(15) { m.geom[2] > 0 }, "модель загрузилась")
    let web = h.subviewsDeep.first { $0 is WKWebView } as? WKWebView; web?.evaluateJavaScript("window.__e='';addEventListener('error',e=>{window.__e=e.message+' '+e.lineno});window.__n=0;(function f(){requestAnimationFrame(f);window.__n++})()")
    // Экран погашен или закрыт: кадры не идут сами, поэтому проверка двигает их вручную.
    let pump = Timer(timeInterval: 0.033, repeats: true) { _ in web?.evaluateJavaScript("document.hidden&&pet.frame(.033)") }; RunLoop.main.add(pump, forMode: .common)
    for (n, t, low) in [("Dock слева", NSRect(x: a.minX + a.width * 0.25, y: 14, width: 70, height: 70), true), ("Dock справа", NSRect(x: a.maxX - a.width * 0.25, y: 14, width: 70, height: 70), true), ("строка чата слева", NSRect(x: 180, y: a.midY, width: 260, height: 60), false), ("кнопка справа внизу", NSRect(x: a.maxX - 160, y: 190, width: 34, height: 34), false), ("поле у верхнего края", NSRect(x: a.midX - 250, y: v.maxY - 45, width: 500, height: 28), false)] {
        var done = false; let t0 = Date(); r.reach(t, low: low) { done = true }; let got = wait(7) { done }; let w = min(460, 440 * m.s.size * m.shrink), q = Avatar3D.finger ?? .init(x: 9, y: 9), d = hypot(p.frame.midX + q.x * w / 2 - t.midX, p.frame.minY + (q.y + 1) / 2 * 370 * m.shrink - t.midY)
        ok(got && d < 24, "\(n): за \(String(format: "%.1f", Date().timeIntervalSince(t0))) с, палец в \(Int(d)) точках от середины"); if n.hasPrefix("Dock слева") || n.hasPrefix("кнопка") { shot(low ? "low" : "tap") }
    }
    for (n, f) in [("поле внизу", NSRect(x: a.midX - 200, y: 120, width: 500, height: 40)), ("поле вверху", NSRect(x: a.midX - 250, y: v.maxY - 45, width: 500, height: 28))] { var done = false; r.desk(f) { done = true }; _ = wait(4) { done }; for _ in 0..<6 { Avatar3D.key?(); _ = wait(0.08) { false } }; if n == "поле внизу" { shot("typeA"); Avatar3D.key?(); _ = wait(0.1) { false }; shot("typeB") }; let y0 = p.frame.minY + m.geom[0] * 370 * m.shrink, y1 = y0 + 0.62 * 370 * m.shrink; ok(done && m.act == "type" && (y0 >= f.maxY - 1 || y1 <= f.minY + 8), "\(n): села с клавиатурой и не закрывает его"); shot(n == "поле внизу" ? "type" : "type2") }
    var js = "?"; web?.evaluateJavaScript("(window.__e||'без ошибок')+', кадров '+window.__n+', видно '+document.visibilityState") { x, _ in js = x as? String ?? "?" }; _ = wait(2) { js != "?" }; ok(js.hasPrefix("без ошибок"), "страница: " + js)
    r.finish(); ok(wait(5) { m.act == "stand" }, "закончила и спустилась")
    if AXIsProcessTrusted() { for q in ["Safari", "Telegram", "Заметки"] { print("  Dock:", q, Mac.findApp(q).flatMap { Hands.dock($0.1) }?.1 ?? "иконки нет, достанет сама") } } else { print("  доступа к Dock в проверке нет") }
    exit(bad == 0 ? 0 : 1)
}
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
