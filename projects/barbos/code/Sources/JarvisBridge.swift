import Foundation
import Combine

struct JarvisFrame: Decodable {
    func belongs(to id: String) -> Bool { ask == nil || ask == id }
    var type: String?; var ask: String?; var delta: String?; var name: String?; var text: String?; var message: String?
}
struct JarvisAddress {
    static func base(_ raw: String) throws -> URL {
        guard let url = URL(string: raw), url.scheme == "http", ["localhost", "127.0.0.1", "::1"].contains(url.host ?? ""), url.user == nil, url.password == nil, url.query == nil, url.fragment == nil, url.path.isEmpty || url.path == "/" else { throw ModelFailure(message: "Jarvis-мост разрешён только на локальном HTTP-адресе, например http://127.0.0.1:8787.") }
        return url
    }
}
struct JarvisBridge {
    static func health(_ raw: String, session: URLSession = .shared) async throws -> String {
        let base = try JarvisAddress.base(raw)
        var request = URLRequest(url: base.appendingPathComponent("health")); request.timeoutInterval = 5
        let (bytes, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, let object = try JSONSerialization.jsonObject(with: bytes) as? [String:Any], object["ok"] as? Bool == true else { throw ModelFailure(message: "Jarvis-мост не подтвердил готовность.") }
        return "Jarvis-мост доступен · голос \(object["tts"] as? Bool == true ? "подключён" : "системный") · распознавание \(object["stt"] as? Bool == true ? "подключено" : "системное")"
    }
    static func reply(address: String, prompt: String, event: (@Sendable (String, String) -> Void)? = nil) async throws -> String {
        let base = try JarvisAddress.base(address)
        var c = URLComponents(url: base, resolvingAgainstBaseURL: false)!; c.scheme = "ws"
        var request = URLRequest(url: c.url!); request.setValue("http://localhost:5173", forHTTPHeaderField: "Origin"); request.timeoutInterval = 10
        let socket = URLSession.shared.webSocketTask(with: request); socket.resume()
        let deadline = DispatchWorkItem { socket.cancel(with: .goingAway, reason: nil) }; DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: deadline)
        defer { deadline.cancel(); socket.cancel(with: .normalClosure, reason: nil) }
        return try await withTaskCancellationHandler {
            let id = UUID().uuidString
            let bytes = try JSONSerialization.data(withJSONObject: ["type":"ask", "text":prompt, "id":id]); try await socket.send(.string(String(decoding: bytes, as: UTF8.self)))
            var text = ""
            while true {
                try Task.checkCancellation()
                let raw = try await socket.receive()
                let bytes: Data
                switch raw { case .data(let data): bytes = data; case .string(let s): bytes = Data(s.utf8); @unknown default: continue }
                guard let frame = try? JSONDecoder().decode(JarvisFrame.self, from: bytes) else { continue }
                if !frame.belongs(to: id) { continue }
                switch frame.type {
                case "text": text += frame.delta ?? ""; event?("text", text)
                case "tool": event?("tool", frame.name ?? "Инструмент Jarvis")
                case "done": let result = (text.isEmpty ? frame.text ?? "" : text).trimmingCharacters(in: .whitespacesAndNewlines); guard !result.isEmpty else { throw ModelFailure(message: "Jarvis вернул пустой ответ.") }; return result
                case "error": throw ModelFailure(message: frame.message ?? "Ошибка Jarvis-моста")
                case "capture": throw ModelFailure(message: "Jarvis запросил камеру. В нативном Барбосе доступ к камере не подключён; запрос остановлен.")
                default: break // No execution of model-authored UI/HTML.
                }
            }
        } onCancel: { socket.cancel(with: .goingAway, reason: nil) }
    }
}
@MainActor final class JarvisConnection: ObservableObject {
    @Published var status = "Jarvis-мост не проверен"
    @Published var busy = false
    func check(_ address: String) {
        guard !busy else { return }; busy = true
        Task { defer { busy = false }; do { status = try await JarvisBridge.health(address) } catch { status = "Нет связи с Jarvis: \(error.localizedDescription)" } }
    }
    func install() {
        #if os(macOS)
        guard !busy else { return }; busy = true; status = "Загружаю исходный Jarvis и зависимости…"
        Task {
            defer { busy = false }
            do {
                try await Task.detached {
                    guard let script = Bundle.main.resourceURL?.appendingPathComponent("Jarvis/setup-jarvis.sh") else { throw ModelFailure(message: "Установщик Jarvis отсутствует.") }
                    let process = Process(); process.executableURL = URL(fileURLWithPath:"/bin/zsh"); process.arguments = [script.path]
                    process.environment = ProcessInfo.processInfo.environment.merging(["PATH":"/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"]) { _, new in new }
                    process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
                    try process.run(); process.waitUntilExit()
                    guard process.terminationStatus == 0 else { throw ModelFailure(message: "Загрузка Jarvis не завершилась. Проверь сеть/Node.js; подробности — при запуске ~/Barbos/setup-jarvis.sh в Терминале.") }
                }.value
                status = "Jarvis установлен. Запусти start-jarvis.sh в Терминале, затем проверь мост."
            } catch { status = error.localizedDescription }
        }
        #else
        status = "Установка моста выполняется на Mac."
        #endif
    }
}
