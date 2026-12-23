import SwiftUI
import WebKit

/// Отдаёт странице только файлы программы и выбранную модель. В интернет страница не ходит.
final class PetFiles: NSObject, WKURLSchemeHandler {
    static let web = Bundle.main.resourceURL!.appendingPathComponent("Web").standardizedFileURL
    static let mine = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AstraCompanion/model.vrm")
    static var hasMine: Bool { FileManager.default.fileExists(atPath: mine.path) }
    func webView(_ w: WKWebView, start t: WKURLSchemeTask) {
        guard let u = t.request.url else { return }
        let f = u.path == "/model/mine" ? Self.mine : Self.web.appendingPathComponent(u.path).standardizedFileURL
        guard f == Self.mine || f.path.hasPrefix(Self.web.path + "/"), let d = try? Data(contentsOf: f) else { t.didFailWithError(URLError(.fileDoesNotExist)); return }
        let type = ["html": "text/html", "js": "text/javascript"][f.pathExtension] ?? "application/octet-stream"
        t.didReceive(HTTPURLResponse(url: u, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": type, "Content-Length": "\(d.count)", "Content-Security-Policy": "default-src 'self' blob: data: 'unsafe-inline'"])!)
        t.didReceive(d); t.didFinish()
    }
    func webView(_ w: WKWebView, stop t: WKURLSchemeTask) {}
    static func make(_ h: WKScriptMessageHandler, _ frame: CGRect, model: String, still: Bool = false) -> WKWebView {
        let c = WKWebViewConfiguration(); c.setURLSchemeHandler(PetFiles(), forURLScheme: "astra"); c.websiteDataStore = .nonPersistent(); c.userContentController.add(h, name: "pet")
        let w = WKWebView(frame: frame, configuration: c); w.setValue(false, forKey: "drawsBackground")
        w.load(URLRequest(url: URL(string: "astra://app/index.html?m=\(Persona.styles[model] == nil ? model : "vrm")\(Persona.styles[model].map { "&hair=1&s=" + $0 } ?? "")\(still ? "&still=1" : "")")!)); return w
    }
    /// Проверяет, что это действительно VRM, и только потом заменяет прежнюю модель.
    static func install(_ u: URL) -> String? {
        guard let size = try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 300_000_000 else { return "Файл слишком большой или не читается." }
        guard let d = try? Data(contentsOf: u, options: .mappedIfSafe), d.count > 20, d.prefix(4) == Data("glTF".utf8) else { return "Это не VRM-модель. Нужен файл с окончанием .vrm." }
        let n = d.subdata(in: 12..<16).enumerated().reduce(0) { $0 + Int($1.element) << (8 * $1.offset) }
        guard n > 0, 20 + n <= d.count, let j = try? JSONSerialization.jsonObject(with: d.subdata(in: 20..<(20 + n))) as? [String: Any], let e = j["extensions"] as? [String: Any], e["VRM"] != nil || e["VRMC_vrm"] != nil else { return "В файле нет данных VRM-персонажа." }
        do { try FileManager.default.createDirectory(at: mine.deletingLastPathComponent(), withIntermediateDirectories: true); try Data(d).write(to: mine, options: .atomic); return nil } catch { return "Не получилось сохранить модель." }
    }
}

struct Avatar3D: NSViewRepresentable {
    var model: String, version: Int, mood: Mood, act: String, dir: Int, outfit = "", geom: ([CGFloat]) -> Void, look: () -> CGPoint, failed: (String) -> Void
    static var mouth: ((Double) -> Void)?, pat: (() -> Void)?, tap: (() -> Void)?, key: (() -> Void)?, pump: (() -> Void)?, drawn = 0, finger: CGPoint?
    final class Box: NSObject, WKScriptMessageHandler {
        var web: WKWebView?, key = "", mood: Mood = .idle, act = "stand", dir = 0, geom: ([CGFloat]) -> Void = { _ in }, look: () -> CGPoint = { .zero }, failed: (String) -> Void = { _ in }, timer: Timer?, ready = false, last = CGPoint(x: 9, y: 9)
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            let s = m.body as? String ?? ""
            if s == "ready" { ready = true; send(); dress(); Avatar3D.pat = { [weak self] in self?.web?.evaluateJavaScript("pet.pat()") }; Avatar3D.tap = { [weak self] in self?.web?.evaluateJavaScript("pet.tap()") }; Avatar3D.key = { [weak self] in self?.web?.evaluateJavaScript("pet.key()") }; Avatar3D.pump = { [weak self] in self?.web?.evaluateJavaScript("pet.pump()") { v, _ in if let n = v as? Int { Avatar3D.drawn = n } } }; Avatar3D.mouth = { [weak self] v in self?.web?.evaluateJavaScript("pet.mouth(\(v))") } } else if s.hasPrefix("hand ") { let g = s.split(separator: " ").dropFirst().compactMap { Double($0) }; if g.count == 2, g.allSatisfy(\.isFinite) { Avatar3D.finger = CGPoint(x: g[0], y: g[1]) } } else if s.hasPrefix("geom ") { let g = s.split(separator: " ").dropFirst().compactMap { Double($0) }.map { CGFloat($0) }; if g.count == 3, g.allSatisfy(\.isFinite) { geomNow = g; geom(g) } } else { let f = failed; DispatchQueue.main.async { f(s) } }
        }
        var outfit = "", geomNow: [CGFloat] = [0, 0, 0], pats = 0, hand = CGPoint.zero
        func dress() { if ready, !outfit.isEmpty { web?.evaluateJavaScript("pet.wear(\(outfit))") } }
        /// Гладят по голове: курсор водят по ней туда-сюда.
        func feel() {
            guard let w = web, let win = w.window, win.isVisible, geomNow[2] > 0 else { return }
            let s = NSEvent.mouseLocation, moved = hypot(s.x - hand.x, s.y - hand.y); hand = s; let p = w.convert(win.convertPoint(fromScreen: s), from: nil), h = w.bounds.height, y = (w.isFlipped ? h - p.y : p.y) / max(1, h)
            let top = geomNow[2] - (["lotus", "hug"].contains(act) ? max(0, geomNow[1] - 0.12) : 0), on = act == "lie" ? w.bounds.contains(p) && y < 0.4 : abs(p.x - w.bounds.midX) < h * 0.13 && y < top + 0.03 && y > top - 0.2
            pats = on && moved > 3 && NSEvent.pressedMouseButtons == 0 ? pats + 1 : max(0, pats - 1); if pats >= 5 { pats = 3; web?.evaluateJavaScript("pet.pat()") }
        }
        func send() { if ready { web?.evaluateJavaScript("pet.mood('\(mood.js)');pet.act('\(act)',\(dir))") } }
        func tick() { guard ready else { return }; feel(); let p = look(); if hypot(p.x - last.x, p.y - last.y) > 0.02 { last = p; web?.evaluateJavaScript("pet.look(\(p.x),\(p.y))") } }
    }
    func makeCoordinator() -> Box { Box() }
    func makeNSView(context c: Context) -> NSView { let v = NSView(); c.coordinator.timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak b = c.coordinator] _ in b?.tick() }; return v }
    func updateNSView(_ v: NSView, context c: Context) {
        let b = c.coordinator; b.look = look; b.failed = failed; b.geom = geom
        if b.key != "\(model)\(version)" {
            b.key = "\(model)\(version)"; b.ready = false; b.last = .init(x: 9, y: 9); b.web?.removeFromSuperview()
            let w = PetFiles.make(b, v.bounds, model: model); w.autoresizingMask = [.width, .height]; v.addSubview(w); b.web = w
        }
        if b.outfit != outfit { b.outfit = outfit; b.dress() }
        if b.mood != mood || b.act != act || b.dir != dir { b.mood = mood; b.act = act; b.dir = dir; b.send() }
    }
    static func dismantleNSView(_ v: NSView, coordinator b: Box) { b.timer?.invalidate(); b.web?.configuration.userContentController.removeAllScriptMessageHandlers(); b.web = nil }
}
extension Mood { var js: String { switch self { case .idle: "idle"; case .listening: "listening"; case .thinking: "thinking"; case .talking: "talking"; case .dancing: "dancing"; case .sleeping: "sleeping" } } }

/// Картинка образа для карточек: 3D показываем готовым снимком, чтобы не грузить видеокарту.
struct PersonaView: View {
    var id: String, fps = 30.0
    static let shots = Persona.styles.compactMapValues { NSImage(contentsOf: PetFiles.web.appendingPathComponent("preview-\($0).png")) }
    var body: some View {
        if let i = Self.shots[id] { Image(nsImage: i).resizable().scaledToFit() }
        else if id == "mine" || Persona.styles[id] != nil { Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 60, weight: .ultraLight)).frame(maxWidth: .infinity, maxHeight: .infinity) }
        else { FigureView(persona: id, mood: .idle, fps: fps) }
    }
}

final class StillShooter: NSObject, WKScriptMessageHandler {
    var state = ""
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { state = m.body as? String ?? "?" }
    static func run(_ dir: String, model: String) -> Bool {
        let h = StillShooter(), w = PetFiles.make(h, .init(x: 0, y: 0, width: 440, height: 400), model: model, still: true), pre = model == "vrm" || model == "mine" ? "3d" : model
        let win = NSWindow(contentRect: .init(x: -4000, y: -4000, width: 440, height: 400), styleMask: [.borderless], backing: .buffered, defer: false); win.contentView = w; win.orderBack(nil)
        let end = Date() + 25; while h.state != "ready", !h.state.hasPrefix("error"), Date() < end { RunLoop.main.run(until: Date() + 0.05) }
        w.evaluateJavaScript("JSON.stringify([devicePixelRatio, document.querySelector('canvas').width, document.querySelector('canvas').getContext('webgl2').getContextAttributes().antialias])") { r, _ in print("качество:", r ?? "-") }
        print("3D:", h.state.isEmpty ? "нет ответа" : h.state); guard h.state == "ready" else { return false }
        for (m, t, a) in [("idle", 1.0, "stand"), ("talking", 1.55, "stand"), ("sleeping", 1.0, "stand")] + ["sit", "cross", "lean", "chin", "lotus", "hug", "lie", "stretch", "peek", "wave", "walk", "jump", "type", "game", "tap", "dig"].map { ("idle", 1.4, $0) } {
            var got = false
            w.evaluateJavaScript("pet.still('\(m)',\(t),'\(a)',1)") { r, e in got = true; if let s = r as? String, let d = Data(base64Encoded: String(s.split(separator: ",").last ?? "")) { try? d.write(to: URL(fileURLWithPath: "\(dir)/\(pre)-\(m)\(a == "stand" ? "" : "-\(a)\(t)").png")) } else { print(m, e as Any) } }
            while !got, Date() < end { RunLoop.main.run(until: Date() + 0.02) }
        }
        for (n, l, dye) in [("ears", "'ears','tail'", "pink"), ("glasses", "'glasses'", "mint"), ("santa", "'santa'", "red"), ("crown", "'crown','glasses'", "black"), ("phones", "'phones'", "sky"), ("hoodie", "'hoodie','pack','beanie'", "mint"), ("sweater", "'sweater','skirt','shades'", "red"), ("dress", "'dress','bow','wings'", "pink"), ("pajama", "'pajama','scarf','halo'", "sky"), ("sitdress", "'dress','scarf'", "lilac"), ("sitpack", "'skirt','pack'", "mint"), ("sitwings", "'wings','hoodie'", "black")] {
            var got = false
            w.evaluateJavaScript("pet.wear([\(l)],'\(dye)',true);pet.pat();pet.still('idle',1,'\(n.hasPrefix("sit") ? n == "sitpack" ? "lotus" : "sit" : "stand")',0)") { r, e in got = true; if let s = r as? String, let d = Data(base64Encoded: String(s.split(separator: ",").last ?? "")) { try? d.write(to: URL(fileURLWithPath: "\(dir)/\(pre)-wear-\(n).png")) } else { print(n, e as Any) } }
            let stop = Date() + 8; while !got, Date() < stop { RunLoop.main.run(until: Date() + 0.02) }
        }
        return true
    }
}
