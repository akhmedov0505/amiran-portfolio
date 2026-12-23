import Foundation

struct LocalModel: Identifiable, Hashable { var id: String; var thinks: Bool }

/// Разговор с локальной моделью Ollama на этом же Mac.
enum Brain {
    static let base = "http://127.0.0.1:11434"
    /// Сколько процентов памяти свободно, по мнению macOS.
    static var room: Int { var v: Int32 = 0, n = MemoryLayout<Int32>.size; return sysctlbyname("kern.memorystatus_level", &v, &n, nil, 0) == 0 ? Int(v) : 100 }
    /// Большая модель недавно ответила и ещё лежит в памяти.
    static var warm = Date.distantPast
    static func big(_ m: LocalModel) -> Bool { m.id.hasPrefix("gemma3") }
    /// Большую модель берёт, только если память позволяет: иначе ноутбук начнёт тормозить, а видеокарта откажет.
    static func pick(_ all: [LocalModel], _ want: String) -> LocalModel? {
        guard let m = all.first(where: { $0.id == want }) else { return nil }
        return big(m) && room < 40 && Date().timeIntervalSince(warm) > 110 ? all.first { !big($0) && !$0.thinks } ?? m : m
    }
    static func options(_ m: LocalModel, _ limit: Int) -> [String: Any] { big(m) ? ["num_ctx": 2048, "num_batch": 128, "num_predict": min(limit, 300)] : ["num_ctx": 4096, "num_predict": limit] }
    static func drop(_ m: LocalModel) async {
        var r = URLRequest(url: URL(string: base + "/api/generate")!, timeoutInterval: 10); r.httpMethod = "POST"; r.httpBody = try? JSONSerialization.data(withJSONObject: ["model": m.id, "keep_alive": 0]); _ = try? await URLSession.shared.data(for: r); warm = .distantPast
    }
    /// Разговор: если большая модель не справилась, освобождает память и отвечает лёгкой.
    static func talk(_ all: [LocalModel], _ m: LocalModel, system: String, history: [ChatMessage], onText: @escaping (String) -> Void) async throws -> String {
        if let small = big(m) ? all.first(where: { !big($0) && !$0.thinks }) : nil {
            if let r = try? await ask(model: m, system: system, history: history, onText: onText), !r.isEmpty { warm = Date(); return r }
            try Task.checkCancellation(); await drop(m); return try await ask(model: small, system: system, history: history, onText: onText)
        }
        return try await ask(model: m, system: system, history: history, onText: onText)
    }
    static func models() async -> [LocalModel] {
        guard let (d, _) = try? await URLSession.shared.data(from: URL(string: base + "/api/tags")!),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let m = j["models"] as? [[String: Any]] else { return [] }
        return m.compactMap { x in (x["name"] as? String).map { LocalModel(id: $0, thinks: (x["capabilities"] as? [String] ?? []).contains("thinking")) } }
    }
    static func ask(model: LocalModel, system: String, history: [ChatMessage], limit: Int? = nil, onText: @escaping (String) -> Void) async throws -> String {
        var req = URLRequest(url: URL(string: base + "/api/chat")!, timeoutInterval: big(model) ? 45 : 180)
        req.httpMethod = "POST"
        var body: [String: Any] = ["model": model.id, "stream": true, "keep_alive": "2m",
            "options": options(model, limit ?? (model.thinks ? 1500 : 400)),
            "messages": [["role": "system", "content": system]] + history.suffix(16).map { ["role": $0.mine ? "user" : "assistant", "content": String($0.text.prefix(1200))] }]
        if model.thinks { body["think"] = true }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        var out = ""
        for try await line in bytes.lines {
            guard let j = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { continue }
            if let m = j["message"] as? [String: Any], let c = m["content"] as? String, !c.isEmpty { out += c; onText(out) }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
