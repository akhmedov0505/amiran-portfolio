import SwiftUI
import AppKit
import UniformTypeIdentifiers

final class AppModel: ObservableObject {
    @Published var s: SavedState { didSet { Disk.later(s); if s.flows != oldValue.flows { onFlows() } } }
    @Published var mood: Mood = .idle
    @Published var bubble = ""
    @Published var tab = 0
    @Published var draft = ""
    @Published var noteDraft = ""
    @Published var hearing = ""
    @Published var streaming: String?
    @Published var busy = false
    @Published var models: [LocalModel] = []
    @Published var files: [URL] = []
    @Published var cpu = 0.0
    @Published var ram = 0.0
    @Published var flowID: UUID?
    @Published var nodeID: UUID? { didSet { if nodeID != recording { recording = nil } } }
    @Published var active: Set<UUID> = []
    @Published var runningFlow: UUID?
    @Published var search = ""
    @Published var pan = CGSize.zero
    @Published var zoom = 1.0
    @Published var dragFrom: (id: UUID, port: Int, at: CGPoint)?
    @Published var palette = false
    @Published var undo: [[Flow]] = []
    @Published var redo: [[Flow]] = []
    @Published var weather = ""
    @Published var rates = ""
    @Published var track = ""
    @Published var taskDraft = ""
    @Published var petVisible = true
    @Published var modelVersion = 0
    @Published var act = "stand"
    @Published var dir = 0
    @Published var shrink = 1.0
    var geom: [CGFloat] = [0, 0, 0] // стопы, сиденье и макушка: доли высоты картинки
    func loadModel() {
        let p = NSOpenPanel(); p.title = "Выбери 3D-модель"; p.message = "Файл с окончанием .vrm"; p.allowedContentTypes = [UTType(filenameExtension: "vrm") ?? .data]
        guard p.runModal() == .OK, let u = p.url else { return }
        if let e = PetFiles.install(u) { answer(e) } else { modelVersion += 1; become(Persona.by("mine")) }
    }
    func modelFailed(_ e: String) { guard persona.is3D else { return }; s.persona = "astra"; answer("Не получилось показать 3D-модель, поэтому пока я нарисованная.") }
    var onFlows: () -> Void = {}
    @Published var recording: UUID? { didSet { if recording != oldValue { onFlows() } } } // блок, для которого ждём нажатия клавиши
    @Published var keyBusy: Set<UUID> = [] // клавиши, занятые другой командой или программой
    func record(_ k: UInt16, _ mods: NSEvent.ModifierFlags) {
        guard let id = recording else { return }; recording = nil
        if k == 53 { return }; guard let v = Keys.name(k, mods) else { return }
        edit { f in if let j = f.nodes.firstIndex(where: { $0.id == id }) { f.nodes[j].value = v } }
    }
    var dragStart: CGPoint?, panStart: CGSize?
    private var flowTask: Task<Void, Never>?
    let speaker = Speaker(), listener = Listener()
    private var bubbleTimer: Timer?, tick: Timer?, danceEnd: Date?, lastTouch = Date(), chat: Task<Void, Never>?
    private var speaking = false

    init() {
        s = Disk.load()
        speaker.onLevel = { Avatar3D.mouth?($0) }
        speaker.onChange = { [weak self] on in self?.speaking = on; self?.settle() }
        tick = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.second() }
        refreshModels()
    }
    var persona: Persona { Persona.by(s.persona) }
    var mode: Mode { Mode(rawValue: s.mode) ?? .chat }

    func refreshModels() { Task { let m = await Brain.models(); await MainActor.run { self.models = m; if !m.isEmpty, !m.contains(where: { $0.id == self.s.model }) { self.s.model = (m.first { $0.id.hasPrefix("gemma3") } ?? m[0]).id } } } }
    private func second() {
        cpu = Mac.cpu(); ram = Mac.ram()
        let due = s.reminders.filter { $0.date <= Date() }
        if !due.isEmpty {
            let ids = Set(due.map(\.id)); s.reminders.removeAll { ids.contains($0.id) }
            for r in due where r.daily == true { var d = r.date; while d <= Date() { d = Calendar.current.date(byAdding: .day, value: 1, to: d)! }; s.reminders.append(Reminder(text: r.text, date: d, daily: true)) }
            s.reminders.sort { $0.date < $1.date }
            NSSound(named: "Glass")?.play()
            answer("⏰ " + due.map(\.text).joined(separator: ". "), sticky: true)
        }
        if Date() > chirpAt { chirpAt = Date() + .random(in: 2400...5400); if Soul.isMia(s), s.roam, petVisible, !busy, bubble.isEmpty, mood == .idle, runningFlow == nil { show(Soul.say(ram > 0.93 ? "ram" : "idle", s, else: "")) } } // редкая реплика, без звука
        if let d = danceEnd, d < Date() { danceEnd = nil }
        settle()
    }
    private var chirpAt = Date() + 2400
    func touch() { lastTouch = Date(); settle() }
    func settle() {
        let m: Mood = mood == .listening && busyListening ? .listening : speaking ? .talking : busy ? .thinking : danceEnd != nil ? .dancing : Date().timeIntervalSince(lastTouch) > 300 && (!(s.roam && persona.is3D) || CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) > 300) ? .sleeping : .idle
        if m != mood { mood = m }
    }
    private(set) var busyListening = false

    func show(_ t: String, sticky: Bool = false) {
        bubble = t; bubbleTimer?.invalidate()
        bubbleTimer = Timer.scheduledTimer(withTimeInterval: sticky ? 30 : max(5, min(18, Double(t.count) / 12)), repeats: false) { [weak self] _ in self?.bubble = "" }
    }
    func answer(_ raw: String, sticky: Bool = false) {
        var t = raw
        if ["jarvis", "cat", "robot"].contains(s.persona) { for (a, b) in [("Записала:", "Записал:"), ("Не нашла", "Не нашёл"), ("что нашла:", "что нашёл:"), ("Не смогла", "Не смог"), ("Нажала", "Нажал"), ("Спрятала", "Спрятал"), ("Напечатала", "Напечатал"), ("Подготовила", "Подготовил"), ("Открыла", "Открыл"), ("Поставила", "Поставил"), ("Я запуталась", "Я запутался")] { t = t.replacingOccurrences(of: a, with: b) } }
        s.messages.append(ChatMessage(mine: false, text: t)); let out = Soul.spoken(t); show(out, sticky: sticky); lastTouch = Date()
        if s.speak { speaker.say(out.replacingOccurrences(of: "Источник: \\S+", with: "", options: .regularExpression), voice: s.voice, pitch: s.pitch, rate: s.rate) }
        settle()
    }
    func dance(_ sec: Double = 9) { danceEnd = Date() + sec; lastTouch = Date(); settle() }
    var outfit: String { "[" + s.wear.compactMap { Wear(rawValue: $0).map { "'\($0.rawValue)'" } }.joined(separator: ",") + "],'\(Wear.dyes.contains { $0.0 == s.dye } ? s.dye : "lilac")',\(s.snow)" }
    func wear(_ w: Wear, _ on: Bool) { // «Сними шапку» и «сними очки» снимают ту, что надета.
        let same = Wear.sets.first { $0.contains(w) }?.map(\.rawValue) ?? [], twin: [Wear: Wear] = [.santa: .beanie, .glasses: .shades]
        s.wear.removeAll { $0 == w.rawValue || (on ? same.contains($0) : $0 == twin[w]?.rawValue) }; if on { s.wear.append(w.rawValue) } }
    func become(_ p: Persona) {
        if p.id == "mine", !PetFiles.hasMine { loadModel(); return }
        let wasDefault = Persona.all.contains { $0.name == s.name }
        s.persona = p.id; s.style = p.style; s.pitch = p.pitch; s.rate = p.rate
        if wasDefault { s.name = p.name }
        answer(p.hello)
    }

    func mic() {
        if busyListening { listener.end(); return }
        speaker.stop(); speaking = false; busyListening = true; mood = .listening; hearing = ""; show("Слушаю…", sticky: true)
        listener.start(partial: { [weak self] t in self?.hearing = t; self?.show(t, sticky: true) }, done: { [weak self] t, err in
            guard let self else { return }
            self.busyListening = false; self.hearing = ""; self.bubble = ""; self.lastTouch = Date(); self.settle()
            if let t { self.send(t) } else if let err { self.answer(err) } else { self.show("Я ничего не расслышала") }
        })
    }
    func cancel() { chat?.cancel(); chat = nil; busy = false; streaming = nil; speaker.stop(); settle() }

    private var work: Task<Void, Never>?
    var pending: Draft? // сообщение ждёт «да»
    func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        speaker.stop(); files = []; lastTouch = Date()
        s.messages.append(ChatMessage(mine: true, text: text))
        let c = Parser.clean(text, name: s.name); chirpAt = Date() + 2400
        if let d = pending { pending = nil; if reply(c, d) { return } }
        for f in s.flows { if let n = f.phrase(c) { run(f, from: n); return } }
        if let p = Persona.all.first(where: { p in groups("^(?:превратись в|стань|превратись|позови) (.+)$", c).map { Mac.norm($0[1]).hasPrefix(String(Mac.norm(p.title).prefix(4))) || Mac.norm($0[1]).hasPrefix(String(Mac.norm(p.name).prefix(4))) } ?? false }) { become(p); return }
        if mode == .code { if case .mode(let x)? = Parser.parse(c) { perform(.mode(x)) } else { code() }; return }
        if groups("^(?:создай|сделай|напиши|придумай)(?: мне)? .*(сайт|страниц|код(?![а-я])|программ|скрипт|игр[уы]|html|python)", c) != nil, Plan.message(c) == nil { s.mode = "code"; code(); return }
        if let p = Plan.quick(c) { plan(p); return }
        if Plan.maybe(c) || (mode == .task && Parser.parse(c) == nil), Plan.many(c) || Parser.parse(c) == nil, let m = models.first(where: { Brain.big($0) }).flatMap({ Brain.pick(models, $0.id) }) ?? models.first(where: { $0.id == s.model }) {
            busy = true; settle()
            chat = Task { let p = await Plan.ask(c, model: m); if Task.isCancelled { return }
                await MainActor.run { self.busy = false; if !p.isEmpty { self.plan(p) } else if let a = Parser.parse(c) { self.perform(a) } else if self.mode == .task { self.answer("Не поняла, какие тут шаги. Скажи проще: «открой Safari и найди рецепт блинов».") } else { self.think() } } }
            return
        }
        if let a = Parser.parse(c) { perform(a) } else { think() }
    }
    // MARK: просьбы из нескольких шагов
    func start(_ steps: [Deed]) {
        guard let f = steps.first else { return }; let rest = Array(steps.dropFirst())
        switch f {
        case .command(let t):
            if let a = Parser.parse(t) { perform(a) } else { answer("Не поняла шаг «\(t)», пропускаю.") }
            go(rest)
        case .message(let who, let text): seek(Draft(text: text.replacingOccurrences(of: "\n", with: " "), left: who, rest: rest), first: true)
        }
    }
    /// Остальные шаги просьбы: после паузы и когда договорит.
    private func go(_ rest: [Deed]) { if !rest.isEmpty { Task { @MainActor in await self.work?.value; self.work = nil; try? await Task.sleep(nanoseconds: 900_000_000); if self.s.speak { await self.untilQuiet() }; self.start(rest) } } }
    /// Ищет следующего человека. Когда все найдены, показывает, что и кому уйдёт.
    private func seek(_ start: Draft, first: Bool = false) {
        busy = true; settle(); if first { show("Ищу в Telegram: " + start.left.joined(separator: ", ")) }
        Task.detached {
            var d = start, err: String?
            do {
                if first { try TG.prepare() }
                while let n = d.left.first {
                    let f = try TG.find(n); if f.count > 1 { d.options = Array(f.prefix(6)); break }
                    d.left.removeFirst(); if let x = f.first { if !d.chats.contains(x) { d.chats.append(x) } } else { d.missing.append(n) }
                }
                TG.clear()
            } catch { err = (error as? TG.Fail)?.text ?? "Не получилось." }
            let done = d, fail = err
            await MainActor.run {
                self.busy = false; self.settle(); if let fail { self.answer(fail); self.go(done.rest); return }
                var w = done; w.at = Date()
                if let n = w.left.first { self.pending = w; self.answer("Для «\(n)» нашла несколько чатов: " + w.options.enumerated().map { "\($0.offset + 1) — \($0.element)" }.joined(separator: ", ") + ". Назови номер.", sticky: true); return }
                let no = w.missing.isEmpty ? "" : " Не нашла: \(w.missing.joined(separator: ", "))."
                if w.chats.isEmpty { self.answer("Никому не пишу." + no); self.go(w.rest); return }
                self.pending = w; self.answer("С аккаунта \(Apps.account). Кому: \(w.chats.joined(separator: ", ")). Текст: «\(w.text)».\(no) Отправить? Скажи «да» или «нет».", sticky: true)
            }
        }
    }
    /// Ответ на вопрос Мии. false: человек заговорил о другом, черновик отменён.
    private func reply(_ c: String, _ old: Draft) -> Bool {
        guard Date().timeIntervalSince(old.at) < 300 else { return false }; var d = old; let t = TG.words(c).joined(separator: " ")
        if groups("^(нет|не надо|отмена|отмени|стоп|не отправляй)$", t) != nil { answer(Soul.say("stop", s, else: "Хорошо, не отправляю.")); go(d.rest); return true }
        if !d.options.isEmpty {
            let nums = ["первый": 1, "первая": 1, "второй": 2, "вторая": 2, "третий": 3, "третья": 3, "четвертый": 4, "пятый": 5, "шестой": 6]
            let i = Int(t) ?? nums[t] ?? (d.options.filter { TG.words($0).joined(separator: " ") == t }.count == 1 ? d.options.firstIndex { TG.words($0).joined(separator: " ") == t }! + 1 : 0)
            guard d.options.indices.contains(i - 1) else { return false }
            let x = d.options[i - 1]; if !d.chats.contains(x) { d.chats.append(x) }; d.options = []; d.left.removeFirst(); seek(d); return true
        }
        guard groups("^(да|да отправь|да отправляй|отправь|отправляй|ага да|давай)$", t) != nil else { return false }
        busy = true; settle(); show("Отправляю…"); let job = d
        Task.detached {
            var ok: [String] = [], bad: [String] = []
            do { try TG.prepare(); for x in job.chats { do { try TG.write(job.text, in: x, send: true); ok.append(x) } catch { bad.append((error as? TG.Fail)?.text ?? x) } } } catch { bad.append((error as? TG.Fail)?.text ?? "ошибка") }
            let a = ok, b = bad
            await MainActor.run { self.busy = false; self.settle()
                self.answer((a.isEmpty ? "Ничего не отправила." : "Отправила: \(a.joined(separator: ", ")).") + (b.isEmpty ? "" : " Не вышло: \(b.joined(separator: "; "))."))
                self.go(job.rest) }
        }
        return true
    }
    /// Режим «Код»: пишет модель для программирования, если она есть.
    private func code() {
        if late({ self.code() }) { return }
        guard let m = models.first(where: { $0.id.contains("coder") }) ?? models.first(where: { $0.id == s.model }) else { answer("Не вижу локальную модель. Для кода нужен запущенный Ollama."); refreshModels(); return }
        busy = true; streaming = ""; settle(); let h = Array(s.messages.suffix(4)), large = models.first { Brain.big($0) && $0.id != m.id }
        chat = Task {
            if let large, Date().timeIntervalSince(Brain.warm) < 130 { await Brain.drop(large) } // две модели сразу в память не помещаются
            let r = try? await Brain.ask(model: m, system: Soul.coder, history: h, limit: 1600) { t in DispatchQueue.main.async { if self.busy { self.streaming = t } } }
            if Task.isCancelled { return }
            await MainActor.run { self.busy = false; self.streaming = nil; self.answer(r.flatMap { $0.isEmpty ? nil : $0 } ?? "Модель не ответила. Попробуй ещё раз чуть позже.") }
        }
    }
    /// Режим «Задача»: сначала показывает план, потом идёт по шагам.
    private func plan(_ p: [Deed]) {
        if p.count > 1 { s.messages.append(ChatMessage(mine: false, text: "План:\n" + p.enumerated().map { "\($0.offset + 1). " + { switch $0 { case .command(let t): Plan.upper(t); case .message(let w, let t): "Написать в Telegram: \(w.joined(separator: ", ")). «\(t)»" } }($0.element) }.joined(separator: "\n"))) }
        start(p)
    }
    /// Список моделей ещё не пришёл: ждёт его и продолжает, а не жалуется.
    private func late(_ go: @escaping () -> Void) -> Bool {
        guard models.isEmpty, !asked else { asked = false; return false }; asked = true; busy = true; settle()
        chat = Task { let m = await Brain.models(); if Task.isCancelled { await MainActor.run { self.asked = false }; return }; await MainActor.run { self.busy = false; self.models = m; if !m.isEmpty, !m.contains(where: { $0.id == self.s.model }) { self.s.model = (m.first { $0.id.hasPrefix("gemma3") } ?? m[0]).id }; go() } }
        return true
    }
    private var asked = false
    private func think() {
        if late({ self.think() }) { return }
        guard let m = Brain.pick(models, s.model) else { answer("Не вижу локальную модель. Команды работают, а для разговора нужен запущенный Ollama."); refreshModels(); return }
        busy = true; streaming = ""; settle()
        let sys = Soul.prompt(s), all = models
        let h = (Soul.isMia(s) ? Soul.sample(s) : []) + s.messages.suffix(8).map { ChatMessage(mine: $0.mine, text: Soul.spoken($0.text)) }
        chat = Task {
            do {
                let r = try await Brain.talk(all, m, system: sys, history: h) { t in DispatchQueue.main.async { if self.busy { self.streaming = t } } }
                if Task.isCancelled { return }
                await MainActor.run { self.busy = false; self.streaming = nil; self.answer(r.isEmpty ? Soul.say("lost", self.s, else: "Я запуталась в мыслях. Спроси чуть проще?") : r) }
            } catch {
                if Task.isCancelled { return }
                await MainActor.run { self.busy = false; self.streaming = nil; self.answer("Модель не ответила. Попробуй ещё раз чуть позже.") }
            }
        }
    }
    // MARK: команды из блоков
    var flowIndex: Int? { s.flows.firstIndex { $0.id == flowID } }
    func edit(_ f: (inout Flow) -> Void) { guard let i = flowIndex else { return }; snapshot(); f(&s.flows[i]) }
    func snapshot() { undo.append(s.flows); if undo.count > 60 { undo.removeFirst() }; redo = [] }
    func undoEdit() { if let f = undo.popLast() { redo.append(s.flows); s.flows = f } }
    func redoEdit() { if let f = redo.popLast() { undo.append(s.flows); s.flows = f } }
    func addFlow(_ f: Flow) { snapshot(); s.flows.append(f); flowID = f.id; nodeID = nil; pan = .zero; zoom = 1 }
    func addNode(_ k: NodeKind) {
        let new = Node(kind: k); let sel = nodeID
        edit { f in
            var n = new
            if let p = f.nodes.first(where: { $0.id == sel }) ?? f.nodes.max(by: { $0.y < $1.y }) {
                n.x = p.x; n.y = p.y + 104
                while f.nodes.contains(where: { abs($0.x - n.x) < 180 && abs($0.y - n.y) < 70 }) { n.x += 200 }
                f.nodes.append(n)
                if k.info.group != .trigger { let port = (0..<p.kind.ports.count).first { f.next(p.id, $0).isEmpty }; if let port, f.canLink(p.id, n.id) { f.links.append(Link(from: p.id, port: port, to: n.id)) } }
            } else { f.nodes.append(n) }
        }
        nodeID = new.id
    }
    func deleteNode(_ id: UUID) { edit { f in f.nodes.removeAll { $0.id == id }; f.links.removeAll { $0.from == id || $0.to == id } }; if nodeID == id { nodeID = nil } }
    func connect(_ a: UUID, _ port: Int, _ b: UUID) { edit { f in if f.canLink(a, b), !f.links.contains(where: { $0.from == a && $0.port == port && $0.to == b }) { f.links.append(Link(from: a, port: port, to: b)) } } }
    func stopFlow() { flowTask?.cancel(); flowTask = nil; runningFlow = nil; active = [] }
    func run(_ f: Flow, from: UUID? = nil) {
        stopFlow(); runningFlow = f.id; lastTouch = Date()
        flowTask = Task { @MainActor in
            await Runner().run(f, from: from.map { [$0] } ?? Runner.starts(f)) { n in
                self.active = [n.id]; let r = await self.exec(n)
                try? await Task.sleep(nanoseconds: 250_000_000); return r
            }
            if !Task.isCancelled { self.runningFlow = nil; self.active = [] }
        }
    }
    private func untilQuiet() async { try? await Task.sleep(nanoseconds: 300_000_000); var i = 0; while speaking, i < 150, !Task.isCancelled { i += 1; try? await Task.sleep(nanoseconds: 200_000_000) } }
    @MainActor func exec(_ n: Node) async -> Int {
        let v = n.value.trimmingCharacters(in: .whitespaces)
        func check(_ r: String) { if r.hasPrefix("Не ") { answer(r) } }
        switch n.kind {
        case .phrase, .hotkey, .loop: break
        case .ifApp:
            guard let (_, u) = Mac.findApp(v) else { return 1 }
            return NSWorkspace.shared.runningApplications.contains { $0.bundleURL?.resolvingSymlinksInPath() == u.resolvingSymlinksInPath() } ? 0 : 1
        case .ifTime:
            let p = v.split(separator: ":").compactMap { Int($0) }, c = Calendar.current.dateComponents([.hour, .minute], from: Date())
            return p.isEmpty ? 1 : (c.hour! * 60 + c.minute! >= p[0] * 60 + (p.count > 1 ? p[1] : 0) ? 0 : 1)
        case .ask:
            let a = NSAlert(); a.messageText = s.name; a.informativeText = v.isEmpty ? "Продолжить?" : v; a.addButton(withTitle: "Да"); a.addButton(withTitle: "Нет"); NSApp.activate()
            return a.runModal() == .alertFirstButtonReturn ? 0 : 1
        case .delay: try? await Task.sleep(nanoseconds: UInt64(max(0, min(86400, Double(v.replacingOccurrences(of: ",", with: ".")) ?? 1)) * 1e9))
        case .openURL:
            let e = v.contains("%") ? v : (v.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? v); let r = await visit(e); check(r)
        case .openApp: check(await Hands.open(v))
        case .closeApp: check(Mac.closeApp(v))
        case .openFile:
            if !FileManager.default.fileExists(atPath: v) || !NSWorkspace.shared.open(URL(fileURLWithPath: v)) { answer("Не получилось открыть файл «\((v as NSString).lastPathComponent)».") }
        case .typeText, .pressKey:
            guard Keys.trusted() else { answer("Чтобы нажимать клавиши, мне нужно разрешение: Системные настройки → Конфиденциальность и безопасность → Универсальный доступ."); stopFlow(); return 0 }
            if n.kind == .typeText { Keys.type(v) } else if !Keys.press(v) { answer("Не понимаю клавиши «\(v)».") }
        case .pressItem:
            let p = v.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            let r = p.count == 2 ? await Apps.press(p[1], in: p[0]) : await Apps.press(v, in: nil); if !r.hasPrefix("Нажала") { answer(r); stopFlow() }
        case .telegram: let p = v.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }; show(p.count == 2 ? Apps.telegram(p[0], p[1]) : Apps.telegram(nil, v))
        case .hideAll: _ = Apps.hide(nil)
        case .notify: NSSound(named: "Glass")?.play(); show("🔔 " + v, sticky: true)
        case .say: answer(v); if s.speak { await untilQuiet() }
        case .volume: if let x = Int(v) { check(Mac.setVolume(x)) }
        case .musicPlay: check(Mac.music("play"))
        case .musicPause: check(Mac.music("pause"))
        case .musicNext: check(Mac.music("next"))
        case .note: s.notes.insert(Note(text: v), at: 0)
        case .task: s.tasks.append(TaskItem(text: v))
        case .dance: dance()
        case .become: if let p = Persona.all.first(where: { Mac.norm($0.title) == Mac.norm(v) || ($0.id == "vrm" && Mac.norm(v) == Mac.norm("Мия 3D")) }) { become(p) } else { answer("Не знаю образ «\(v)».") }
        }
        return 0
    }
    // MARK: данные виджетов
    func refreshWeather() { Task { let r = await Weather.get(s.city); await MainActor.run { self.weather = r } } }
    func refreshRates() { let c = s.currency; Task {
        var r = "нет связи"
        if let (d, _) = try? await URLSession.shared.data(from: URL(string: "https://open.er-api.com/v6/latest/USD")!), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let x = (j["rates"] as? [String: Double])?[c.uppercased()] { r = x.formatted(.number.precision(.fractionLength(x > 1000 ? 0 : 2)).locale(Locale(identifier: "ru_RU"))) }
        let out = r; await MainActor.run { self.rates = out } } }
    func music(_ c: String) { let r = Mac.music(c); if r.hasPrefix("Не ") { answer(r) } else { track = Mac.track() } }

    /// Дело, которое Мия делает руками: следующий шаг ждёт, пока она закончит.
    private func hand(_ f: @escaping @MainActor () async -> String) { busy = true; settle(); work = Task { @MainActor in let r = await f(); self.busy = false; self.answer(r) } }
    private func browse(_ t: String) async -> Bool { await Hands.browse(t) }
    private func visit(_ u: String) async -> String {
        let t = u.contains("://") ? u : "https://" + u; guard URL(string: t)?.host != nil, await Hands.browse(Hands.short(t)) else { return Mac.openSite(u) }; return "Готово, открыла \(URL(string: t)?.host?.replacingOccurrences(of: "www.", with: "") ?? "сайт")."
    }
    func perform(_ a: Action) {
        let ru = Locale(identifier: "ru_RU")
        switch a {
        case .openApp(let q): hand { await Hands.open(q) }
        case .closeApp(let q): answer(Mac.closeApp(q))
        case .openSite(let u): hand { await self.visit(u) }
        case .search(let q): hand { if !(await self.browse(q)) { Mac.query("https://www.google.com/search", "q", q) }; return "Ищу «\(q)» в интернете." }
        case .youtube(let q): Mac.query("https://www.youtube.com/results", "search_query", q); answer("Ищу «\(q)» на YouTube.")
        case .volume(let v): answer(Mac.setVolume(v))
        case .volumeBy(let d): answer(Mac.setVolume(Mac.volume() + d))
        case .music(let c): let r = Mac.music(c); if c == "play", r.hasPrefix("Включаю") { dance() }; answer(r)
        case .remind(let t, let d):
            s.reminders.append(Reminder(text: t, date: d)); s.reminders.sort { $0.date < $1.date }
            let f = Calendar.current.isDateInToday(d) ? d.formatted(.dateTime.locale(ru).hour().minute()) : d.formatted(.dateTime.locale(ru).day().month(.wide).hour().minute())
            answer("Хорошо, напомню (\(f)): \(t)")
        case .note(let t): s.notes.insert(Note(text: t), at: 0); answer("Записала: \(t)")
        case .showNotes: answer(s.notes.isEmpty ? "Заметок пока нет." : "Твои заметки: " + s.notes.prefix(5).map(\.text).joined(separator: "; ") + ".")
        case .findFile(let q):
            busy = true; settle()
            Mac.findFiles(q) { u in self.busy = false; self.files = u; self.answer(u.isEmpty ? "Не нашла файлов с названием «\(q)»." : "Вот что нашла: \(u.count). Нажми на файл в чате, и я покажу его в Finder.") }
        case .weather(let c):
            busy = true; settle(); let city = c ?? s.city
            Task { let r = await Weather.get(city); await MainActor.run { self.busy = false; self.answer(r) } }
        case .press(let w, let q): busy = true; settle(); Task { @MainActor in let r = await Apps.press(w, in: q); self.busy = false; self.answer(r) }
        case .type(let t): Task { @MainActor in self.answer(await Apps.type(t)) }
        case .hide(let q): answer(Apps.hide(q))
        case .apps: answer(Apps.list())
        case .folder(let q): answer(Apps.folder(q))
        case .telegram(let to?, let t) where !to.hasPrefix("@"): start([.message(Plan.names(to), t)])
        case .telegram(let to, let t): answer(Apps.telegram(to, t))
        case .screenshot: answer(Apps.system("/System/Applications/Utilities/Screenshot.app", "Открыла снимок экрана: выбери область."))
        case .screensaver: answer(Apps.system("/System/Library/CoreServices/ScreenSaverEngine.app", "Включаю заставку."))
        case .wear, .undress, .dye, .snow:
            guard Persona.styles[s.persona] != nil else { answer("Гардероб есть только у Мии. Скажи «стань мимимишной» или «стань кубической»."); return }
            switch a {
            case .wear(let id, let on): if let w = Wear(rawValue: id) { wear(w, on); answer(on ? Soul.say("wear", s, else: "Готово! Как тебе?") : Soul.say("off", s, else: "Сняла.")) }
            case .undress: s.wear = []; answer(Soul.say("off", s, else: "Всё лишнее сняла."))
            case .dye(let c): s.dye = c; answer(Soul.say("dye", s, else: "Новый цвет куртки. Мне идёт?"))
            case .snow(let on): s.snow = on; answer(on ? Soul.say("snow", s, else: "Пусть идёт снег!") : Soul.say("nosnow", s, else: "Снег закончился."))
            default: break }
        case .mode(let x): if let m = Mode(rawValue: x) { s.mode = x; answer(Soul.say(x, s, else: "Режим «\(m.title)».")) }
        case .wiki(let q): busy = true; settle(); chat = Task { let r = await Wiki.ask(q); if Task.isCancelled { return }; await MainActor.run { self.busy = false; if let r { self.answer(r.0 + "\n\nИсточник: " + r.1) } else { self.think() } } }
        case .praise: Avatar3D.pat?(); answer(Soul.say("praise", s, else: "Спасибо! Мне очень приятно."))
        case .time: answer("Сейчас " + Date().formatted(.dateTime.locale(ru).hour().minute()) + ".")
        case .date: answer("Сегодня " + Date().formatted(.dateTime.locale(ru).weekday(.wide).day().month(.wide)) + ".")
        case .stats: answer("Процессор загружен на \(Int(cpu * 100))%, память на \(Int(ram * 100))%, на диске свободно \(Mac.freeDisk()).")
        case .dance: dance(); answer(Soul.say("dance", s, else: "Смотри, как я умею!"))
        case .help: answer("Я открываю, прячу и закрываю программы и сайты, нажимаю кнопки и пункты меню («в Safari нажми Новая вкладка»), печатаю текст, переключаю режимы («режим код»), открываю папки, переодеваюсь («надень корону», «покрась куртку в красный», «стань кубической»), пишу людям в Telegram («открой Telegram и напиши Маме и Диме, что я задержусь»), выполняю несколько просьб подряд, ищу файлы и в интернете, меняю громкость, включаю музыку, ставлю напоминания и таймеры, записываю заметки, говорю погоду и просто болтаю. А ещё могу превратиться: скажи «стань Джарвисом»!")
        }
    }
}
