import SwiftUI

enum Mood { case idle, listening, thinking, talking, dancing, sleeping }

/// Гардероб Мии. Из каждой четвёрки (верх, голова, глаза, спина) надевается одна вещь, остальное можно сочетать.
enum Wear: String, CaseIterable, Identifiable { case hoodie, sweater, dress, pajama, skirt, ears, santa, beanie, crown, phones, bow, halo, glasses, shades, scarf, pack, wings, tail
    var id: String { rawValue }
    static let tops: [Wear] = [.hoodie, .sweater, .dress, .pajama], hats: [Wear] = [.ears, .santa, .beanie, .crown, .phones, .bow, .halo], lenses: [Wear] = [.glasses, .shades], backs: [Wear] = [.pack, .wings], sets = [tops, hats, lenses, backs]
    static let rows: [(String, [Wear])] = [("Одежда", tops + [.skirt]), ("На голову", hats), ("Аксессуары", lenses + [.scarf] + backs + [.tail])]
    var title: String { switch self { case .ears: "Кошачьи ушки"; case .tail: "Хвостик"; case .santa: "Новогодняя шапка"; case .crown: "Корона"; case .phones: "Наушники"; case .glasses: "Очки"; case .hoodie: "Худи"; case .sweater: "Свитер"; case .dress: "Платье"; case .pajama: "Пижама"; case .skirt: "Юбка"; case .beanie: "Вязаная шапка"; case .bow: "Бантик"; case .halo: "Нимб"; case .shades: "Тёмные очки"; case .scarf: "Шарф"; case .pack: "Рюкзак"; case .wings: "Крылышки" } }
    static let dyes = [("lilac", "Сиреневая", "сирен|фиолет|лилов"), ("mint", "Мятная", "мятн|зелен|зелён"), ("pink", "Розовая", "розов"), ("sky", "Голубая", "голуб|син"), ("red", "Красная", "красн"), ("black", "Чёрная", "черн|чёрн")]
    static func find(_ s: String) -> Wear? { let t = s.lowercased(); return [("уш", Wear.ears), ("хвост", .tail), ("наушник", .phones), ("шапк|колпак", .santa), ("корон", .crown), ("очки|очков", .glasses), ("вязан|бини", .beanie), ("бант", .bow), ("нимб", .halo), ("(темн|тёмн|солнечн|солнцезащ|крут)\\S* очк", .shades), ("шарф", .scarf), ("рюкзак|портфель", .pack), ("крыл", .wings), ("худи|толстовк|кофт", .hoodie), ("свитер", .sweater), ("пижам", .pajama), ("юбк", .skirt), ("плать", .dress)].last { groups($0.0, t) != nil }?.1 }
}
struct Persona: Identifiable {
    let id, title, name, style: String
    let pitch, rate: Double
    let hello: String
    /// Виды Мии: одна модель, разная сборка.
    static let styles = ["vrm": "real", "cute": "cute", "cube": "cube"]
    var is3D: Bool { Self.styles[id] != nil || id == "mine" }
    static let all = [
        Persona(id: "vrm", title: "Реалистичная Мия", name: "Мия", style: "живая, уверенная, тёплая, с лёгкой дерзостью и юмором", pitch: 1.27, rate: 0.53, hello: "Ну привет. Да, это я, в полный рост."),
        Persona(id: "cute", title: "Мимимишная Мия", name: "Мия", style: "милая, весёлая, ласковая, но с хитринкой и дерзким юмором", pitch: 1.5, rate: 0.53, hello: "Приветик! Маленькая, зато характер прежний."),
        Persona(id: "cube", title: "Кубическая Мия", name: "Мия", style: "весёлая, дерзкая, с юмором, любит всё строить из кубиков", pitch: 1.5, rate: 0.54, hello: "Привет! Я из кубиков, и мне это идёт."),
        Persona(id: "astra", title: "Луна", name: "Луна", style: "милая и дружелюбная", pitch: 1.12, rate: 0.47, hello: "Приветик! Я снова Луна."),
        Persona(id: "jarvis", title: "Джарвис", name: "Джарвис", style: "вежливый британский дворецкий с сухим юмором, говоришь о себе в мужском роде и обращаешься «сэр»", pitch: 0.7, rate: 0.48, hello: "К вашим услугам, сэр."),
        Persona(id: "cat", title: "Котик", name: "Мурзик", style: "ленивый, но добрый кот, говоришь о себе в мужском роде и иногда добавляешь «мяу»", pitch: 1.35, rate: 0.5, hello: "Мяу! Кто тут звал кота?"),
        Persona(id: "robot", title: "Робот", name: "Болтик", style: "весёлый робот, говоришь о себе в мужском роде, любишь точность", pitch: 0.95, rate: 0.55, hello: "Бип-буп! Системы в норме."),
        Persona(id: "mine", title: "Моя модель", name: "Моя модель", style: "милая и дружелюбная", pitch: 1.12, rate: 0.5, hello: "Привет! Вот и я.")
    ]
    static func by(_ id: String) -> Persona { all.first { $0.id == id } ?? all[1] }
}

private extension GraphicsContext {
    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ s: GraphicsContext.Shading) { fill(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), with: s) }
    func ring(_ x: Double, _ y: Double, _ r: Double, _ c: Color, _ w: Double, from: Double = 0, to: Double = 360) {
        var p = Path(); p.addArc(center: .init(x: x, y: y), radius: r, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        stroke(p, with: .color(c), style: .init(lineWidth: w, lineCap: .round))
    }
    func rr(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ s: GraphicsContext.Shading) { fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: s) }
    func shape(_ s: GraphicsContext.Shading, _ b: (inout Path) -> Void) { var p = Path(); b(&p); p.closeSubpath(); fill(p, with: s) }
    func line(_ c: Color, _ w: Double, _ b: (inout Path) -> Void) { var p = Path(); b(&p); stroke(p, with: .color(c), style: .init(lineWidth: w, lineCap: .round, lineJoin: .round)) }
}
private func P(_ x: Double, _ y: Double) -> CGPoint { .init(x: x, y: y) }
private func C(_ h: UInt32) -> Color { Color(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) }
private func grad(_ a: UInt32, _ b: UInt32, _ y0: Double, _ y1: Double) -> GraphicsContext.Shading { .linearGradient(Gradient(colors: [C(a), C(b)]), startPoint: P(100, y0), endPoint: P(100, y1)) }
private func star(_ p: inout Path, _ x: Double, _ y: Double, _ r: Double) {
    for i in 0..<10 { let a = Double(i) * .pi / 5 - .pi / 2, q = i % 2 == 0 ? r : r * 0.48; let pt = P(x + cos(a) * q, y + sin(a) * q); i == 0 ? p.move(to: pt) : p.addLine(to: pt) }
}

/// Рисует персонажа в координатах 200×260.
struct Figure {
    var persona: String, mood: Mood, t: Double, look: CGPoint

    var blink: Bool { mood == .sleeping || t.truncatingRemainder(dividingBy: 3.7) < 0.13 }
    var mouth: Double { mood == .talking ? abs(sin(t * 11)) * 0.7 + abs(sin(t * 7.3)) * 0.3 : 0 }

    func draw(_ g0: GraphicsContext, _ size: CGSize) {
        var g = g0
        let k = min(size.width / 200, size.height / 260)
        g.translateBy(x: (size.width - 200 * k) / 2, y: size.height - 260 * k); g.scaleBy(x: k, y: k)
        if persona != "jarvis" { g.oval(100, 250, 46, 6, .color(.black.opacity(0.22))) }
        let bob = mood == .dancing ? -abs(sin(t * 6)) * 9 : sin(t * 2) * 1.6
        g.translateBy(x: 100, y: 248 + bob)
        g.rotate(by: .degrees(mood == .dancing ? sin(t * 6) * 6 : sin(t * 1.1) * 0.8))
        g.scaleBy(x: 1, y: 1 + sin(t * 2) * 0.006); g.translateBy(x: -100, y: -248)
        switch persona { case "jarvis": orb(g); case "cat": cat(g); case "robot": robot(g); default: girl(g) }
        extras(g)
    }

    func extras(_ g: GraphicsContext) {
        if mood == .listening { for i in 0..<3 { let q = (t * 0.7 + Double(i) / 3).truncatingRemainder(dividingBy: 1); g.ring(100, persona == "jarvis" ? 130 : persona == "astra" ? 72 : 100, (persona == "jarvis" ? 80 : 62) + q * (persona == "jarvis" ? 16 : 30), C(0x6EE7F9).opacity(1 - q), 2.5) } }
        if mood == .thinking { for i in 0..<3 { g.oval(150 + Double(i) * 13, 30 - abs(sin(t * 4 + Double(i) * 0.7)) * 7, 4, 4, .color(C(0xC4B5FD))) } }
        if mood == .sleeping { for i in 0..<3 { let q = (t * 0.35 + Double(i) / 3).truncatingRemainder(dividingBy: 1); g.draw(Text("z").font(.system(size: 12 + q * 12, weight: .bold, design: .rounded)).foregroundColor(C(0xC4B5FD).opacity(1 - q)), at: P(150 + q * 28, 60 - q * 45)) } }
        if mood == .dancing { for i in 0..<4 { let q = (t * 0.6 + Double(i) / 4).truncatingRemainder(dividingBy: 1); g.draw(Text(i % 2 == 0 ? "♪" : "♫").font(.system(size: 20)).foregroundColor(C(i % 2 == 0 ? 0xF9A8D4 : 0xA5B4FC).opacity(1 - q)), at: P(i % 2 == 0 ? 22 - q * 10 : 178 + q * 10, 130 - q * 90)) } }
    }

    func arms(_ g: GraphicsContext, _ c: Color, _ hand: Color, _ w: Double) {
        let a = sin(t * 6)
        let l: (CGPoint, CGPoint), r: (CGPoint, CGPoint)
        switch mood {
        case .dancing: l = (P(52, 160 + a * 14), P(42, 138 + a * 24)); r = (P(148, 160 - a * 14), P(158, 138 - a * 24))
        case .thinking: l = (P(62, 192), P(84 + sin(t * 18) * 2, 204)); r = (P(138, 192), P(116 - sin(t * 21) * 2, 204))
        case .listening: l = (P(62, 188), P(74, 204)); r = (P(150, 160), P(146, 122))
        default: l = (P(62, 186), P(66, 206)); r = mood == .talking ? (P(148, 178), P(156, 164 + sin(t * 5) * 5)) : (P(138, 186), P(134, 206))
        }
        g.line(c, w) { $0.move(to: P(76, 166)); $0.addQuadCurve(to: l.1, control: l.0) }
        g.line(c, w) { $0.move(to: P(124, 166)); $0.addQuadCurve(to: r.1, control: r.0) }
        g.oval(l.1.x, l.1.y, w * 0.48, w * 0.48, .color(hand)); g.oval(r.1.x, r.1.y, w * 0.48, w * 0.48, .color(hand))
    }
    func laptop(_ g: GraphicsContext) {
        guard mood == .thinking else { return }
        g.rr(66, 196, 68, 38, 5, grad(0x4B4F6B, 0x2C2F45, 196, 234)); g.rr(58, 232, 84, 6, 3, .color(C(0x8A8FB0)))
        g.fill(Path { star(&$0, 100, 215, 7) }, with: .color(C(0xFDE68A)))
    }

    func girl(_ g: GraphicsContext) {
        let d = mood == .dancing, sway = sin(t * 1.7) * 3 + (d ? sin(t * 6 + 1) * 10 : 0)
        let hair = grad(0x23263A, 0x5B7FD6, 60, 205), skin = grad(0xFFEDE4, 0xFBD5C6, 40, 125), ink = C(0x1B1D2C)
        // длинные волосы сзади
        g.shape(hair) { p in p.move(to: P(64, 56)); p.addCurve(to: P(50 + sway, 196), control1: P(46, 100), control2: P(58 + sway, 150)); p.addQuadCurve(to: P(68 + sway, 182), control: P(60 + sway, 194)); p.addQuadCurve(to: P(82 + sway * 0.6, 200), control: P(74 + sway, 196))
            p.addLine(to: P(118 + sway * 0.6, 200)); p.addQuadCurve(to: P(132 + sway, 182), control: P(126 + sway, 196)); p.addQuadCurve(to: P(150 + sway, 196), control: P(140 + sway, 194)); p.addCurve(to: P(136, 56), control1: P(142 + sway, 150), control2: P(154, 100)) }
        // ноги, чулки, кроссовки
        for s in [-1.0, 1.0] { let x = 100 + s * 9.5
            g.rr(x - 6.5, 168, 13, 34, 5, skin); g.rr(x - 6.5, 190, 13, 46, 5, .color(C(0x20222F))); g.rr(x - 6.5, 190, 13, 3, 1.5, .color(C(0x7AA2FF)))
            g.shape(.color(.white)) { p in p.move(to: P(x - 8, 232)); p.addLine(to: P(x + 8, 232)); p.addQuadCurve(to: P(x + 11, 246), control: P(x + 12, 238)); p.addLine(to: P(x - 11, 246)); p.addQuadCurve(to: P(x - 8, 232), control: P(x - 12, 238)) }
            g.rr(x - 11.5, 243, 23, 5, 2.5, .color(C(0x7AA2FF))) }
        // юбка в складку
        g.shape(grad(0x3A3E54, 0x232636, 155, 184)) { p in p.move(to: P(83, 154)); p.addLine(to: P(117, 154)); p.addLine(to: P(127, 181)); p.addQuadCurve(to: P(73, 181), control: P(100, 187)) }
        for x in [-14.0, -5, 5, 14] { g.line(C(0x171925).opacity(0.7), 1) { $0.move(to: P(100 + x * 0.8, 160)); $0.addLine(to: P(100 + x * 1.3, 182)) } }
        g.rr(95, 104, 10, 14, 4, .color(C(0xF3C4B4)))
        // объёмная куртка и топ
        g.shape(.color(C(0x20222F))) { p in p.move(to: P(90, 114)); p.addLine(to: P(110, 114)); p.addLine(to: P(113, 157)); p.addLine(to: P(87, 157)) }
        for s in [-1.0, 1.0] { g.shape(grad(0xF7F8FC, 0xC9CFDF, 112, 166)) { p in p.move(to: P(100 + s * 9, 113)); p.addQuadCurve(to: P(100 + s * 26, 122), control: P(100 + s * 20, 114)); p.addLine(to: P(100 + s * 27, 160)); p.addQuadCurve(to: P(100 + s * 9, 163), control: P(100 + s * 18, 167)); p.addLine(to: P(100 + s * 6, 130)) }
            g.line(C(0x7AA2FF), 1.6) { $0.move(to: P(100 + s * 9, 114)); $0.addLine(to: P(100 + s * 6.5, 130)); $0.addLine(to: P(100 + s * 9, 162)) } }
        if mood == .thinking { var h = g; h.translateBy(x: 20, y: -10); h.scaleBy(x: 0.8, y: 0.8); laptop(h) }
        // рукава
        let q = sin(t * 6)
        let l: (CGPoint, CGPoint), r: (CGPoint, CGPoint)
        switch mood {
        case .dancing: l = (P(58, 118 + q * 14), P(50, 92 + q * 20)); r = (P(142, 118 - q * 14), P(150, 92 - q * 20))
        case .thinking: l = (P(64, 150), P(86 + sin(t * 18) * 1.5, 158)); r = (P(136, 150), P(114 - sin(t * 21) * 1.5, 158))
        case .listening: l = (P(66, 146), P(74, 164)); r = (P(148, 128), P(136, 92))
        default: l = (P(66, 144), P(69, 164)); r = mood == .talking ? (P(146, 140), P(147, 118 + sin(t * 5) * 4)) : (P(134, 144), P(131, 164)) }
        for (s, c, e) in [(P(78, 122), l.0, l.1), (P(122, 122), r.0, r.1)] {
            g.oval(e.x, e.y, 5, 5.5, skin)
            let m = P(c.x * 0.45 + e.x * 0.55, c.y * 0.35 + e.y * 0.65)
            g.line(C(0xAEB6CB), 14.5) { $0.move(to: s); $0.addQuadCurve(to: m, control: c) }; g.line(C(0xF1F3F9), 12.5) { $0.move(to: s); $0.addQuadCurve(to: m, control: c) } }
        // лицо
        g.shape(skin) { p in p.move(to: P(67, 62)); p.addCurve(to: P(89, 102), control1: P(66, 84), control2: P(76, 95)); p.addQuadCurve(to: P(111, 102), control: P(100, 111)); p.addCurve(to: P(133, 62), control1: P(124, 95), control2: P(134, 84)); p.addCurve(to: P(67, 62), control1: P(130, 26), control2: P(70, 26)) }
        for s in [-1.0, 1.0] {
            let x = 100 + s * 15.5, y = 77.0
            g.oval(x + s * 4, 91, 6, 3, .color(C(0xFF8FA3).opacity(0.38)))
            if blink { g.line(ink, 2) { $0.move(to: P(x - 8, y + 1)); $0.addQuadCurve(to: P(x + 8, y + 1), control: P(x, y + 7)) } }
            else {
                var e = g; let ball = Path { p in p.move(to: P(x - 8, y + 1)); p.addCurve(to: P(x + 8, y + 1), control1: P(x - 7, y - 12), control2: P(x + 7, y - 12)); p.addCurve(to: P(x - 8, y + 1), control1: P(x + 7, y + 12), control2: P(x - 7, y + 12)) }
                e.fill(ball, with: .color(.white)); e.clip(to: ball)
                let ix = x + look.x * 2, iy = y + look.y * 1.8
                e.oval(ix, iy, 6.6, 9.2, grad(0x1F2C6B, 0x8FD3FF, 68, 87)); e.oval(ix, iy, 2.8, 4.4, .color(C(0x0F1433))); e.oval(ix, iy + 5.4, 4, 2.4, .color(C(0xD5F3FF).opacity(0.75)))
                e.oval(ix - 2.4, iy - 4, 2.3, 2.8, .color(.white)); e.oval(ix + 2.6, iy + 2.6, 1.1, 1.3, .color(.white)); e.rr(x - 9, y - 11, 18, 5, 1, .color(C(0x8A93B8).opacity(0.35)))
                g.line(ink, 2.5) { $0.move(to: P(x + s * 9.5, y - 3)); $0.addQuadCurve(to: P(x - s * 7.5, y - 4), control: P(x + s * 1.5, y - 13)) }
                g.line(ink, 1.6) { $0.move(to: P(x + s * 8.5, y - 5)); $0.addLine(to: P(x + s * 12, y - 7.5)) }
                g.line(C(0xC58B82), 0.9) { $0.move(to: P(x - 4, y + 9.5)); $0.addQuadCurve(to: P(x + 4, y + 9.5), control: P(x, y + 11)) }
            }
            g.line(C(0x3A4364), 1.2) { $0.move(to: P(x - 6, 62.5)); $0.addQuadCurve(to: P(x + 6, 62.5), control: P(x, mood == .thinking ? 64 : 59.5)) }
        }
        g.line(C(0xE0A698), 1) { $0.move(to: P(99.5, 88)); $0.addLine(to: P(100.5, 89.5)) }
        if mouth > 0.12 { g.oval(100, 97, 3.6, 1.2 + mouth * 3.6, .color(C(0xB83A55))) } else { g.line(C(0xB5505F), 1.4) { $0.move(to: P(95.5, 96)); $0.addQuadCurve(to: P(104.5, 96), control: P(100, 99.5)) } }
        // чёлка прядями и боковые локоны
        g.shape(grad(0x2B2F47, 0x3E5596, 24, 90)) { p in p.move(to: P(63, 78)); p.addCurve(to: P(100, 21), control1: P(54, 40), control2: P(74, 21)); p.addCurve(to: P(137, 78), control1: P(126, 21), control2: P(146, 40))
            p.addQuadCurve(to: P(126, 53), control: P(132, 66)); p.addQuadCurve(to: P(119, 69), control: P(125, 63)); p.addQuadCurve(to: P(111, 50), control: P(113, 60)); p.addQuadCurve(to: P(101, 71), control: P(108, 64)); p.addQuadCurve(to: P(94, 50), control: P(95, 62)); p.addQuadCurve(to: P(83, 69), control: P(91, 63)); p.addQuadCurve(to: P(76, 53), control: P(77, 62)); p.addQuadCurve(to: P(63, 78), control: P(68, 66)) }
        for s in [-1.0, 1.0] { g.shape(grad(0x2F3654, 0x6E95E8, 55, 132)) { p in p.move(to: P(100 + s * 36, 54)); p.addCurve(to: P(100 + s * 33 + sway * 0.4, 130), control1: P(100 + s * 44, 82), control2: P(100 + s * 42 + sway * 0.4, 108)); p.addCurve(to: P(100 + s * 28, 60), control1: P(100 + s * 30, 106), control2: P(100 + s * 34, 80)) } }
        g.line(C(0x9DB8F5).opacity(0.6), 2.6) { $0.move(to: P(74, 42)); $0.addQuadCurve(to: P(124, 40), control: P(98, 31)) }
        for x in [88.0, 104, 116] { g.line(C(0x7C99E0).opacity(0.35), 1) { $0.move(to: P(100 + (x - 100) * 0.5, 26)); $0.addQuadCurve(to: P(x, 58), control: P(x, 38)) } }
        // наушники
        g.line(C(0xE9ECF5), 5) { $0.move(to: P(62, 66)); $0.addCurve(to: P(138, 66), control1: P(56, 6), control2: P(144, 6)) }
        for s in [-1.0, 1.0] { g.rr(100 + s * 40 - 7, 58, 14, 26, 6, grad(0xFFFFFF, 0xBFC7DA, 58, 84)); g.oval(100 + s * 41, 71, 3.4, 5.5, .color(mood == .listening ? C(0x6EE7F9) : C(0x7AA2FF))) }
    }

    func cat(_ g: GraphicsContext) {
        let fur = grad(0xF7A95B, 0xE27F33, 40, 240), dark = C(0xBF5F1E), cream = C(0xFFF0DC)
        let w = sin(t * 2.3) * 14
        g.line(C(0xE27F33), 15) { $0.move(to: P(134, 226)); $0.addCurve(to: P(170 + w, 158), control1: P(176, 232), control2: P(156, 186)) }
        g.oval(100, 193, 42, 54, fur); g.oval(100, 208, 25, 32, .color(cream))
        g.oval(80, 241, 15, 8, .color(cream)); g.oval(120, 241, 15, 8, .color(cream))
        laptop(g); arms(g, C(0xEC9040), cream, 17)
        for s in [-1.0, 1.0] {
            g.shape(fur) { p in p.move(to: P(100 + s * 54, 88)); p.addLine(to: P(100 + s * 50, 28)); p.addLine(to: P(100 + s * 14, 54)) }
            g.shape(.color(C(0xFFB9B0))) { p in p.move(to: P(100 + s * 46, 68)); p.addLine(to: P(100 + s * 45, 42)); p.addLine(to: P(100 + s * 26, 56)) } }
        g.oval(100, 100, 57, 50, fur)
        for x in [86.0, 100, 114] { g.line(dark, 5) { $0.move(to: P(x, 54)); $0.addLine(to: P(x, x == 100 ? 74 : 68)) } }
        g.oval(100, 122, 25, 17, .color(cream))
        for s in [-1.0, 1.0] {
            let x = 100 + s * 24.0
            if blink { g.line(C(0x3B2314), 3) { $0.move(to: P(x - 9, 98)); $0.addQuadCurve(to: P(x + 9, 98), control: P(x, 105)) } }
            else { g.oval(x, 97, 11, 12.5, .color(C(0xC8F27A))); g.oval(x + look.x * 3, 97 + look.y * 3, 5, 9.5, .color(C(0x20180F))); g.oval(x + look.x * 3 - 2, 92 + look.y * 3, 2.3, 2.6, .color(.white)) }
            for d in [-5.0, 4] { g.line(.white.opacity(0.85), 1.4) { $0.move(to: P(100 + s * 28, 119 + d * 0.5)); $0.addLine(to: P(100 + s * 66, 117 + d * 1.6)) } }
        }
        g.shape(.color(C(0xE0637A))) { p in p.move(to: P(94, 111)); p.addLine(to: P(106, 111)); p.addLine(to: P(100, 117)) }
        if mouth > 0.12 { g.oval(100, 125, 6, 2 + mouth * 5, .color(C(0x8E2B3E))) }
        else { g.line(C(0x7A4322), 2) { $0.move(to: P(90, 121)); $0.addQuadCurve(to: P(100, 118), control: P(96, 127)); $0.addQuadCurve(to: P(110, 121), control: P(104, 127)) } }
    }

    func robot(_ g: GraphicsContext) {
        let m = grad(0xF4F7FB, 0xB4C0D4, 40, 230), edge = C(0x7C8BA6), glow = C(0x5EEAD4)
        for s in [-1.0, 1.0] { g.rr(100 + s * 17 - 7, 212, 14, 26, 5, .color(edge)); g.rr(100 + s * 17 - 13, 234, 26, 14, 7, m) }
        g.rr(90, 140, 20, 18, 4, .color(edge)); g.rr(66, 152, 68, 66, 20, m); g.rr(82, 170, 36, 24, 7, .color(C(0x1E293B)))
        g.line(glow, 2.4) { p in p.move(to: P(86, 182)); for i in 0...14 { p.addLine(to: P(86 + Double(i) * 2, 182 + sin(t * 6 + Double(i)) * (mood == .talking ? 7 : 3))) } }
        laptop(g); arms(g, edge, C(0xE8EDF5), 13)
        g.line(edge, 4) { $0.move(to: P(100, 52)); $0.addLine(to: P(100, 32)) }
        g.oval(100, 28, 7, 7, .color(mood == .listening || Int(t * 1.5) % 2 == 0 ? C(0xFB7185) : C(0xFDA4AF)))
        g.rr(38, 84, 14, 32, 6, .color(edge)); g.rr(148, 84, 14, 32, 6, .color(edge))
        g.rr(46, 50, 108, 96, 30, m); g.rr(57, 64, 86, 66, 21, .color(C(0x14202F)))
        for s in [-1.0, 1.0] { let x = 100 + s * 20 + look.x * 4, y = 90 + look.y * 4
            if blink { g.rr(x - 9, y, 18, 4, 2, .color(glow)) } else { g.rr(x - 8, y - 10, 16, 21, 8, .color(glow)); g.oval(x - 2, y - 4, 2.6, 3.4, .color(.white)) } }
        if mouth > 0.12 { g.rr(88, 113 - mouth * 4, 24, 3 + mouth * 9, 4, .color(glow)) }
        else { g.line(glow, 3) { $0.move(to: P(89, 113)); $0.addQuadCurve(to: P(111, 113), control: P(100, 121)) } }
    }

    func orb(_ g: GraphicsContext) {
        let c = P(100, 130), a = C(0x67E8F9), b = C(0x38BDF8), warm = C(0xFCD34D)
        let speed = mood == .thinking ? 3.2 : mood == .dancing ? 4 : 1.0, dim = mood == .sleeping ? 0.4 : 1.0
        g.fill(Path(ellipseIn: CGRect(x: 12, y: 42, width: 176, height: 176)), with: .radialGradient(Gradient(colors: [b.opacity(0.5 * dim), C(0x0B2545).opacity(0.55), .clear]), center: c, startRadius: 4, endRadius: 88))
        g.ring(c.x, c.y, 76, a.opacity(0.35 * dim), 1.5)
        for i in 0..<3 { let s = t * 40 * speed + Double(i) * 120; g.ring(c.x, c.y, 76, a.opacity(0.95 * dim), 4, from: s, to: s + 62) }
        for i in 0..<4 { let s = -t * 62 * speed + Double(i) * 90; g.ring(c.x, c.y, 64, b.opacity(0.9 * dim), 7, from: s, to: s + 38) }
        for i in 0..<60 { let q = Double(i) * .pi / 30 + t * 0.15; let r = 52.0, l = 2 + (mood == .talking ? abs(sin(t * 9 + Double(i) * 0.9)) * 11 : mood == .listening ? abs(sin(t * 5 + Double(i) * 0.5)) * 6 : 2)
            g.line(a.opacity(0.85 * dim), 1.8) { $0.move(to: P(c.x + cos(q) * (r - l), c.y + sin(q) * (r - l))); $0.addLine(to: P(c.x + cos(q) * r, c.y + sin(q) * r)) } }
        let r = 25 + sin(t * 2.4) * 1.5 + mouth * 7
        g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .radialGradient(Gradient(colors: [.white.opacity(dim), a.opacity(dim), b.opacity(0.4 * dim)]), center: P(c.x + look.x * 6, c.y + look.y * 6), startRadius: 0, endRadius: r))
        for i in 0..<3 { let q = t * 0.9 * speed + Double(i) * 2.1; g.oval(c.x + cos(q) * 84, c.y + sin(q) * 84, 3, 3, .color(warm.opacity(dim))) }
    }
}

struct FigureView: View {
    var persona: String, mood: Mood
    var look: () -> CGPoint = { .zero }
    var fps = 30.0
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / fps)) { tl in
            Canvas { g, s in Figure(persona: persona, mood: mood, t: tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100000), look: look()).draw(g, s) }
        }
    }
}
