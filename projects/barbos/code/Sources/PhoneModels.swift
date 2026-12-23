import Foundation

struct PhoneCredentials: Codable { var endpoint = "http://127.0.0.1:8791"; var token = "" }
struct PhoneJob: Decodable, Identifiable {
    var id: String; var due: Double; var title: String; var state: String; var decision: String; var repeats: Int; var sid: String?; var detail: String
    var date: Date { Date(timeIntervalSince1970: due) }
    var stateLabel: String { ["scheduled":"назначен", "dispatching":"запрос отправляется", "queued":"провайдер принял запрос", "ringing":"провайдер сообщает о вызове", "in-progress":"соединение установлено", "completed":"вызов завершён", "busy":"занято", "failed":"ошибка", "no-answer":"нет ответа", "canceled":"отменён", "missed":"пропущен", "unknown":"результат неизвестен — проверь Twilio", "blocked":"заблокирован настройками/лимитом"][state] ?? state }
    var decisionLabel: String { ["snooze":"повтор через 5 минут", "awake":"уже встал", "limit":"лимит повторов", "none":"ответ не распознан"][decision] ?? "нет" }
}
struct PhoneHealth: Decodable { var configured: Bool; var enabled: Bool; var own_number: String; var daily_limit: Int; var speech: Bool; var message: String }
struct PhoneAPIFailure: Decodable { var error: String }
struct PhoneAPI {
    static func base(_ raw: String) throws -> URL {
        guard let url = URL(string: raw), let c = URLComponents(url:url,resolvingAgainstBaseURL:false), let host = c.host, !host.isEmpty, c.user == nil, c.password == nil, c.query == nil, c.fragment == nil, c.path.isEmpty || c.path == "/", c.scheme == "https" || (c.scheme == "http" && ["localhost","127.0.0.1","::1"].contains(host)) else { throw ModelFailure(message:"Укажи HTTPS-адрес сервиса или http://127.0.0.1:8791 для этого Mac.") }
        return url
    }
    static func call<T: Decodable>(_ path: String, credentials: PhoneCredentials, body: Data? = nil, session: URLSession = .shared) async throws -> T {
        guard credentials.token.count >= 32 else { throw ModelFailure(message:"Сначала сохрани токен телефонного сервиса (не меньше 32 символов).") }
        var request = URLRequest(url: try base(credentials.endpoint).appendingPathComponent(path)); request.timeoutInterval = 15
        request.setValue("Bearer " + credentials.token, forHTTPHeaderField:"Authorization")
        if let body { request.httpMethod = "POST"; request.httpBody = body; request.setValue("application/json", forHTTPHeaderField:"Content-Type") }
        let (data,response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ModelFailure(message:(try? JSONDecoder().decode(PhoneAPIFailure.self,from:data).error) ?? "Сервис звонков не подтвердил запрос. Проверь список заданий перед повтором.")
        }
        return try JSONDecoder().decode(T.self,from:data)
    }
}
