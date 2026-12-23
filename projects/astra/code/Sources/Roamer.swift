import AppKit

/// Поза: за что «прикреплена» (сиденье или пол), сколько места нужно сверху и по бокам (доли высоты картинки).
struct Pose { let id: String, seat: Bool, up: CGFloat, half: CGFloat
    static let edge = [Pose(id: "sit", seat: true, up: 0.47, half: 45), Pose(id: "cross", seat: true, up: 0.47, half: 45), Pose(id: "lean", seat: true, up: 0.46, half: 48), Pose(id: "chin", seat: true, up: 0.47, half: 45),
        Pose(id: "lotus", seat: false, up: 0.53, half: 62), Pose(id: "hug", seat: false, up: 0.55, half: 48), Pose(id: "lie", seat: false, up: 0.36, half: 170), Pose(id: "game", seat: true, up: 0.47, half: 45)]
    static let floor = [edge[4], edge[5], edge[6], Pose(id: "stretch", seat: false, up: 0.95, half: 60)]
}

/// Верхний край чужого окна, на который можно сесть. Координаты экрана, начало слева снизу.
struct Perch: Equatable { var id: Int, rect: NSRect
    static let least: CGFloat = 0.6 // меньше этого Мия не уменьшается
    /// Во сколько раз уменьшиться, чтобы поместиться над окном. nil: места совсем нет.
    func fit(_ screen: NSRect, up: CGFloat) -> CGFloat? { let s = (screen.maxY - rect.maxY) / up; return s < Self.least ? nil : min(1, s) }
    /// Окна идут от переднего к заднему. Возвращает точки на открытой части верхнего края.
    static func spots(_ all: [Perch], in screen: NSRect, up: CGFloat, half: CGFloat = 45) -> [(Perch, CGFloat, CGFloat)] {
        var out: [(Perch, CGFloat, CGFloat)] = []
        for (i, w) in all.enumerated() where w.rect.width >= 300 && w.rect.height >= 150 && w.rect.maxY > screen.minY + 120 {
            guard let k = w.fit(screen, up: up) else { continue }; let h = half * k
            for x in stride(from: max(w.rect.minX, screen.minX) + h + 15, through: min(w.rect.maxX, screen.maxX) - h - 15, by: 20) where open(x, w.rect.maxY, all[..<i], h) { out.append((w, x, k)) }
        }
        return out
    }
    static func open(_ x: CGFloat, _ y: CGFloat, _ front: ArraySlice<Perch>, _ half: CGFloat = 45) -> Bool {
        !front.contains { $0.rect.intersects(NSRect(x: x - half, y: y - 12, width: half * 2, height: 24)) }
    }
    /// Только номера и рамки окон: заголовки и содержимое не читаются, разрешение на запись экрана не нужно.
    static var testing: Int? // проверка видит только своё окно
    static func onScreen() -> [Perch] {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).compactMap {
            guard $0[kCGWindowLayer as String] as? Int == 0, ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0.05, let id = $0[kCGWindowNumber as String] as? Int, testing == nil || testing == id,
                  let b = $0[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.width > 60, r.height > 40 else { return nil }
            return Perch(id: id, rect: NSRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height))
        }
    }
}

/// Верх окна персонажа прозрачный, поэтому ему можно заходить за край экрана.
final class PetPanel: NSPanel { override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r } }

/// Мия сама гуляет по низу экрана, запрыгивает на окна и сидит на них.
final class Roamer {
    enum Place { case floor, window(Int, CGFloat), free }
    private enum Move { case walk(to: CGFloat), jump(from: NSPoint, to: NSPoint, t: Double, len: Double) }
    let m: AppModel, pet: NSPanel
    private(set) var place = Place.free
    private var move: Move?, after: (() -> Void)?, timer: Timer?, last = Date(), next = Date() + 6, dragging = false, fast = false
    init(_ m: AppModel, _ pet: NSPanel) { self.m = m; self.pet = pet; pace(false) }

    /// Сколько места нужно над краем: у маленькой Мии голова больше, а шапке нужен запас.
    private func room(_ p: Pose) -> CGFloat {
        guard m.geom[2] > 0, m.geom[2] > m.geom[1] else { return p.up }; let span = m.geom[2] - m.geom[1], hat = Wear.hats.contains { m.s.wear.contains($0.rawValue) } ? CGFloat(0.07) : 0
        return ["lotus": span + 0.09, "hug": span + 0.11, "lie": p.up, "stretch": p.up][p.id, default: span + 0.03] + hat
    }
    private var pose = Pose.edge[0], recent: [String] = []
    private var full: CGFloat { min(440, 370 * m.s.size) }
    private var k: CGFloat { m.s.size * m.shrink }
    private var tall: CGFloat { full * m.shrink }
    private var feet: CGFloat { m.geom[0] * tall }
    private var seat: CGFloat { m.geom[1] * tall }
    private var head: CGFloat { m.geom[2] * tall }
    private var base: CGFloat { pose.seat ? seat : feet }
    private var area: NSRect { (pet.screen ?? NSScreen.main)?.frame ?? pet.frame }
    private var screen: NSRect { (pet.screen ?? NSScreen.main)?.visibleFrame ?? pet.frame }
    private var active: Bool { m.s.roam && m.persona.is3D && pet.isVisible && m.geom[2] > 0 }
    var sitting: Bool { if case .window = place { return move == nil }; return false }
    private func shrink(_ v: CGFloat) { if abs(m.shrink - v) > 0.01 { m.shrink = v } }
    /// Где персонажа можно взять мышью. Ноги не закрывают окно под ней, а голова — строку меню.
    var grab: NSRect {
        let f = pet.frame; guard m.persona.is3D else { return NSRect(x: f.midX - 62 * k, y: f.minY, width: 124 * k, height: 260 * k) }
        let rest = move == nil && Pose.edge.contains { $0.id == m.act }, low = rest ? base : 0, half = (rest ? pose.half : 50) * k
        let r = NSRect(x: f.midX - half, y: f.minY + low, width: half * 2, height: rest ? room(pose) * tall * 0.95 : max(40, (head > 0 ? head : tall)))
        return r.maxY > screen.maxY && r.minY < screen.maxY ? NSRect(x: r.minX, y: r.minY, width: r.width, height: screen.maxY - r.minY) : r
    }

    private func pace(_ f: Bool) {
        guard timer == nil || f != fast else { return }; fast = f; timer?.invalidate(); last = Date()
        let t = Timer(timeInterval: f ? 1 / 60 : 0.1, repeats: true) { [weak self] _ in self?.tick() }; RunLoop.main.add(t, forMode: .common); timer = t
    }
    private func act(_ a: String, _ d: Int = 0) { if m.act != a { m.act = a }; if m.dir != d { m.dir = d } }
    private func put(_ p: NSPoint) { pet.setFrameOrigin(NSPoint(x: p.x - pet.frame.width / 2, y: p.y)) }
    private var here: NSPoint { NSPoint(x: pet.frame.midX, y: pet.frame.minY) }
    private func rest(_ a: Double, _ b: Double) { next = Date() + .random(in: a...b) }

    func grabbed() { dragging = true; move = nil; after = nil; pace(false); if active { act("jump") } }
    /// Случайная поза из подходящих, без повторов подряд.
    private func pick(_ from: [Pose]) -> Pose? {
        let fresh = from.filter { !recent.contains($0.id) }, p = (fresh.isEmpty ? from : fresh).randomElement()
        if let p { recent.append(p.id); if recent.count > 3 { recent.removeFirst() } }; return p
    }
    func dropped() {
        dragging = false; guard active else { act("stand"); return }
        let edge = here.y + seat, x = here.x, all = Perch.onScreen()
        // Отпустили возле края окна: садится туда. Иначе спускается вниз.
        let near = Pose.edge.flatMap { p in Perch.spots(all, in: area, up: room(p) * full, half: p.half * m.s.size).filter { abs($0.1 - x) < 25 && abs($0.0.rect.maxY - edge) < 110 }.map { (p, $0) } }
        if let y = near.map({ abs($0.1.0.rect.maxY - edge) }).min(), let p = pick(near.filter { abs($0.1.0.rect.maxY - edge) <= y + 1 }.map(\.0)), let t = near.first(where: { $0.0.id == p.id && abs($0.1.0.rect.maxY - edge) <= y + 1 }) { hop(t.1.0, t.1.1, p) } else { down() }
    }

    // MARK: работа руками
    private struct Job { let target: NSRect, act: String, dir: Int, done: () -> Void; var landed: Date?, touched: Date? }
    private var job: Job?, awake: NSObjectProtocol?, pumped = Date.distantPast
    /// Пока Мия работает руками, macOS не должна притормаживать программу, хотя впереди другое окно.
    private var working = false { didSet {
        if working, awake == nil { awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Мия работает руками") }
        else if !working, let a = awake { ProcessInfo.processInfo.endActivity(a); awake = nil }
    } }
    /// Мия на экране и может подойти сама.
    var free: Bool { m.s.hands && m.persona.is3D && pet.isVisible && m.geom[2] > 0 && !dragging }
    private var width: CGFloat { min(460, 440 * k) }
    private func palm() -> CGPoint? { Avatar3D.finger.map { CGPoint(x: $0.x * width / 2, y: ($0.y + 1) / 2 * tall) } }
    private func begin() { let old = job; job = nil; old?.done(); move = nil; after = nil; working = true; place = .free; next = Date() + 8; shrink(min(m.shrink, 0.78)) }
    /// Подходит к цели сбоку и нажимает на неё. `low`: цель внизу экрана, поэтому приседает.
    func reach(_ t: NSRect, low: Bool, done: @escaping () -> Void) {
        begin(); let a = low ? "dig" : "tap", d = t.midX > screen.midX ? 1 : -1, side = CGFloat(d) * (low ? 0.30 : 0.32) * tall
        let to = NSPoint(x: t.midX - side, y: low ? area.minY + 2 - feet : t.midY - 0.62 * tall); job = Job(target: t, act: a, dir: d, done: done); Avatar3D.finger = nil
        let land = { [weak self] in guard let self else { return }; self.act(a, d); self.job?.landed = Date() }
        if low, abs(here.y - (screen.minY - feet)) < 4, abs(to.x - here.x) > 90 { walk(to: to.x) { [weak self] in self?.jump(to: to, then: land) } } else { jump(to: to, then: land) }
    }
    /// Садится с клавиатурой над полем ввода, а если сверху тесно, под ним.
    func desk(_ f: NSRect, done: @escaping () -> Void) {
        begin(); let up = 0.62 * tall, x = min(max(f.midX, screen.minX + 90), screen.maxX - 90), y = f.maxY + up < screen.maxY ? f.maxY - feet + 2 : f.minY - up - 6
        jump(to: NSPoint(x: x, y: y)) { [weak self] in self?.act("type"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { done() } }
    }
    func pocket(_ s: CGFloat) -> NSRect { let d: CGFloat = here.x > screen.midX ? -1 : 1; return NSRect(x: min(max(here.x + d * 150, screen.minX + 60), screen.maxX - 60 - s), y: screen.minY + 0.62 * full * 0.78, width: s, height: s) }
    func finish() { guard working, job == nil else { return }; next = Date() + (m.act == "type" ? 1.2 : 0.8) }
    /// Подводит палец точно к цели, нажимает и сообщает о касании.
    private func aim(_ now: Date, _ dt: Double) {
        guard let j = job, let at = j.landed else { return }; pace(true)
        if let t = j.touched { if now.timeIntervalSince(t) > 0.2 { job = nil; next = now + 8; j.done() }; return }
        var near = false
        if let h = palm() { let e = NSPoint(x: j.target.midX - here.x - h.x, y: j.target.midY - here.y - h.y), g = min(1, dt * 9); near = hypot(e.x, e.y) < 8; put(NSPoint(x: here.x + e.x * g, y: here.y + e.y * g)) }
        let s = now.timeIntervalSince(at); if (near && s > 0.45) || s > (palm() == nil ? 3 : 1.6) { job?.touched = now; Avatar3D.tap?() }
    }

    private func tick() {
        let now = Date(), dt = min(0.05, now.timeIntervalSince(last)); last = now
        if working {
            if now.timeIntervalSince(pumped) > 0.05 { pumped = now; Avatar3D.pump?() }
            if !free { working = false; move = nil; after = nil; let j = job; job = nil; j?.done(); if !dragging { place = .free; act("stand") }; return }
            if let mv = move { step(mv, dt); return }; if job != nil { aim(now, dt); return }
            if now > next { working = false; active ? down() : jump(to: NSPoint(x: here.x, y: screen.minY - feet)) { [weak self] in self?.act("stand") } }; return
        }
        guard active else { if let mv = move, m.s.hands, m.persona.is3D, m.act == "jump" { step(mv, dt); return }; if move != nil || m.act != "stand" { move = nil; after = nil; place = .free; shrink(1); act("stand") }; pace(false); return }
        if dragging { return }
        if let mv = move { step(mv, dt); return }
        if case .window(let id, let dx) = place {
            let all = Perch.onScreen()
            guard let i = all.firstIndex(where: { $0.id == id }) else { down(); return }
            let w = all[i], x = w.rect.minX + dx
            guard dx < w.rect.width - 20, x > screen.minX, x < screen.maxX, w.rect.maxY > screen.minY, let z = w.fit(area, up: room(pose) * full), Perch.open(x, w.rect.maxY, all[..<i], min(45, pose.half) * k) else { sitOnWindow(); return } // окно закрыли другим или развернули: пересаживается
            shrink(z); let p = NSPoint(x: x, y: w.rect.maxY - base), moved = hypot(p.x - here.x, p.y - here.y) > 0.5
            if moved { put(p); still = now }; pace(now.timeIntervalSince(still) < 1)
        } else { pace(false) }
        if m.mood == .dancing, case .floor = place, m.act != "stand" { act("stand"); rest(2, 4) }
        guard now > next, m.mood == .idle, m.bubble.isEmpty, NSEvent.pressedMouseButtons == 0, !grab.contains(NSEvent.mouseLocation) else { return }
        // Полноэкранное видео или игра: не мешаем.
        if let s = pet.screen?.frame, Perch.onScreen().contains(where: { $0.rect.width >= s.width && $0.rect.height >= s.height }) { rest(10, 20); return }
        decide()
    }
    private var still = Date.distantPast

    private func decide() {
        if case .free = place { down(); return }
        let r = Double.random(in: 0..<1)
        if case .window(let id, let dx) = place {
            if r < 0.5, let w = Perch.onScreen().first(where: { $0.id == id }) { // меняет позу на том же месте
                let space = min(dx, w.rect.width - dx) - 10
                if let p = pick(Pose.edge.filter { p in p.id != pose.id && (w.fit(area, up: room(p) * full).map { p.half * m.s.size * $0 <= space } ?? false) }) { settle(p, w); return }
            }
            r < 0.75 ? sitOnWindow() : down(); return
        }
        if m.act == "peek" { stroll(); return }
        if r < 0.45 { sitOnWindow() } else if r < 0.68 { stroll() } else if r < 0.78, NSScreen.screens.count == 1 { peek() } else { lounge() }
    }
    private func settle(_ p: Pose, _ w: Perch) {
        pose = p; shrink(w.fit(area, up: room(p) * full) ?? m.shrink); put(NSPoint(x: here.x, y: w.rect.maxY - base)); act(p.id); rest(12, 28)
    }
    /// Отдыхает внизу экрана: сидит по-турецки, обнимает колени, лежит или потягивается.
    func lounge() { guard let p = pick(Pose.floor) else { return }; pose = p; act(p.id); p.id == "stretch" ? rest(4, 6) : rest(10, 22) }
    /// Уходит за край экрана и выглядывает оттуда.
    private func peek() {
        let left = here.x < screen.midX, x = left ? screen.minX - 22 : screen.maxX + 22
        walk(to: x, free: true) { [weak self] in self?.act("peek", left ? 1 : -1); self?.rest(5, 9) }
    }
    func sitOnWindow() {
        guard active else { return }
        let all = Perch.onScreen(); var s = Pose.edge.flatMap { p in Perch.spots(all, in: area, up: room(p) * full, half: p.half * m.s.size).map { (p, $0) } }
        if case .window(let id, _) = place { let other = s.filter { $0.1.0.id != id }; if !other.isEmpty { s = other } }
        // Сначала выбираем окно, потом позу и место: иначе широкие окна побеждали бы всегда.
        guard let id = Set(s.map(\.1.0.id)).randomElement() else { if case .floor = place { lounge() } else { down() }; return }
        let here1 = s.filter { $0.1.0.id == id }, fits = Pose.edge.filter { p in here1.contains { $0.0.id == p.id } }
        guard let p = pick(fits), let (w, x, _) = here1.filter({ $0.0.id == p.id }).randomElement()?.1 else { return }
        if case .floor = place { walk(to: x + (here.x < x ? -60 : 60)) { [weak self] in self?.hop(w, x, p) } } else { hop(w, x, p) }
    }
    private func hop(_ old: Perch, _ x: CGFloat, _ p: Pose) {
        // Пока шла, окно могли сдвинуть или закрыть.
        guard let w = Perch.onScreen().first(where: { $0.id == old.id }), x > w.rect.minX + 20, x < w.rect.maxX - 20, let z = w.fit(area, up: room(p) * full) else { down(); return }
        pose = p; shrink(z); jump(to: NSPoint(x: x, y: w.rect.maxY - base)) { [weak self] in self?.place = .window(w.id, x - w.rect.minX); self?.act(p.id); self?.rest(15, 35) }
    }
    private func down() {
        shrink(1)
        let x = min(max(here.x, screen.minX + 60), screen.maxX - 60), y = screen.minY - feet
        let land = { [weak self] in guard let self else { return }; self.place = .floor; self.act("stand"); self.rest(4, 10) }
        if abs(here.y - y) < 2, abs(here.x - x) < 2 { land() } else { jump(to: NSPoint(x: x, y: y), then: land) }
    }
    private func stroll() {
        var x = CGFloat.random(in: (screen.minX + 70)...(screen.maxX - 70)); if abs(x - here.x) < 150 { x = here.x < screen.midX ? x + 250 : x - 250 }
        walk(to: x) { [weak self] in self?.act("stand"); self?.rest(5, 14) }
    }
    private func walk(to x: CGFloat, free: Bool = false, then: @escaping () -> Void) {
        let x = free ? x : min(max(x, screen.minX + 60), screen.maxX - 60); put(NSPoint(x: here.x, y: screen.minY - feet))
        after = then; move = .walk(to: x); act("walk", x < here.x ? -1 : 1); pace(true)
    }
    private func jump(to p: NSPoint, then: @escaping () -> Void) {
        let a = here; after = then; move = .jump(from: a, to: p, t: 0, len: 0.55 + min(0.6, hypot(p.x - a.x, p.y - a.y) / 1400)); act("jump", abs(p.x - a.x) < 8 ? 0 : p.x < a.x ? -1 : 1); pace(true)
    }
    private func step(_ mv: Move, _ dt: Double) {
        func finish() { move = nil; let f = after; after = nil; f?() }
        switch mv {
        case .walk(let x):
            // Во время разговора останавливается и дослушивает.
            guard working || m.mood == .idle || m.mood == .sleeping else { act("stand"); return }
            act("walk", x < here.x ? -1 : 1); let d = x - here.x, s = (working ? 420 : 180) * k * dt
            if abs(d) <= s { put(NSPoint(x: x, y: here.y)); finish() } else { put(NSPoint(x: here.x + (d > 0 ? s : -s), y: here.y)) }
        case .jump(let a, let b, let t, let len):
            let n = min(1, t + dt / len); move = .jump(from: a, to: b, t: n, len: len); put(Self.arc(a, b, n)); if n >= 1 { finish() }
        }
    }
    static func arc(_ a: NSPoint, _ b: NSPoint, _ t: Double) -> NSPoint { NSPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t + 4 * 70 * t * (1 - t)) }
}

func roamTests() -> Int {
    var bad = 0; func ok(_ c: Bool, _ t: String) { if !c { bad += 1; print("✗", t) } }
    let s = NSRect(x: 0, y: 60, width: 1440, height: 800), back = Perch(id: 1, rect: NSRect(x: 100, y: 200, width: 800, height: 400)), front = Perch(id: 2, rect: NSRect(x: 100, y: 300, width: 400, height: 500))
    let f = { (w: [Perch]) in Perch.spots(w, in: s, up: 170) }
    ok(!f([back]).isEmpty && f([back]).allSatisfy { $0.1 >= 160 && $0.1 <= 840 && $0.2 == 1 }, "места на свободном окне")
    ok(f([front, back]).contains { $0.0.id == 1 } && f([front, back]).allSatisfy { $0.0.id == 1 && $0.1 >= 545 }, "закрытая часть края и слишком высокое окно")
    ok(f([Perch(id: 3, rect: s)]).isEmpty, "развёрнутое окно: внутри не сидит"); ok(f([Perch(id: 4, rect: NSRect(x: 0, y: 200, width: 200, height: 300))]).isEmpty, "маленькое окно")
    let low = Perch(id: 6, rect: NSRect(x: 100, y: 200, width: 800, height: 541)); ok(f([low]).first.map { abs($0.2 - 0.7) < 0.01 } == true, "мало места: становится меньше")
    ok(f([Perch(id: 5, rect: NSRect(x: 1300, y: 200, width: 600, height: 300))]).allSatisfy { $0.1 <= 1380 }, "окно за краем экрана")
    let a = NSPoint(x: 0, y: 0), b = NSPoint(x: 100, y: 300); ok(Roamer.arc(a, b, 0) == a && Roamer.arc(a, b, 1) == b, "прыжок приходит в цель")
    print("проверок прогулок: ошибок \(bad)"); return bad
}
