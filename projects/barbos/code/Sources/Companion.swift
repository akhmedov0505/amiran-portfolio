import Foundation
import Combine
import Security

struct CompanionSecret: Codable {
    var token = ""
    var owner: Int64? = nil
    var offset = 0
    var enabled = false
}
struct CompanionUpdate: Decodable {
    let update_id: Int
    let message: Message?
    struct Message: Decodable {
        let date: Int
        let text: String?
        let chat: Chat
        let from: User?
    }
    struct Chat: Decodable { let id: Int64; let type: String }
    struct User: Decodable { let id: Int64; let is_bot: Bool }
}
struct CompanionEnvelope<T: Decodable>: Decodable { let ok: Bool; let result: T? }
struct CompanionUser: Decodable { let username: String? }
struct CompanionSent: Decodable { let message_id: Int }
struct CompanionPolicy {
    static func accepts(_ message: CompanionUpdate.Message, owner: Int64, now: Date = Date()) -> Bool {
        message.chat.type == "private" && message.chat.id == owner && message.from?.id == owner && message.from?.is_bot == false && now.timeIntervalSince1970 - Double(message.date) <= 120 && Double(message.date) <= now.timeIntervalSince1970 + 30
    }
}
@MainActor final class CompanionConnection: ObservableObject {
    @Published var tokenDraft = ""
    @Published var status = "Подключи бесплатный канал сообщений на iPhone."
    @Published var enabled = false
    @Published var paired = false
    @Published var pairingLink = ""
    @Published var alerts = false
    private var secret = CompanionSecret()
    private var task: Task<Void, Never>?
    private var pairingCode = ""
    private var pairingExpires = Date.distantPast
    private var generation = UUID()
    var onCommand: ((String) async -> String)?
    private let service = "local.ars.barbos.companion"
    init() {
        let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"bot",kSecReturnData as String:true]
        var item: CFTypeRef?
        let code = SecItemCopyMatching(query as CFDictionary,&item)
        if code == errSecSuccess, let data = item as? Data, let value = try? JSONDecoder().decode(CompanionSecret.self,from:data) { secret = value; paired = value.owner != nil }
        else if code != errSecItemNotFound { status = "Не удалось прочитать подключение из Keychain." }
    }
    private func save() throws {
        let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"bot"]
        let data = try JSONEncoder().encode(secret)
        let code = SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        if code == errSecItemNotFound {
            var add = query; add[kSecValueData as String] = data; add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(add as CFDictionary,nil) == errSecSuccess else { throw ModelFailure(message:"Не удалось сохранить канал в Keychain.") }
        } else if code != errSecSuccess { throw ModelFailure(message:"Не удалось обновить Keychain.") }
    }
    private func api<T: Decodable>(_ method: String, _ payload: [String:Any] = [:]) async throws -> T {
        guard let url = URL(string:"https://api.telegram.org/bot\(secret.token)/\(method)") else { throw ModelFailure(message:"Неверный токен.") }
        var request = URLRequest(url:url); request.httpMethod = "POST"; request.timeoutInterval = 20
        request.setValue("application/json",forHTTPHeaderField:"Content-Type"); request.httpBody = try JSONSerialization.data(withJSONObject:payload)
        do {
            let (data,response) = try await URLSession.shared.data(for:request)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let envelope = try? JSONDecoder().decode(CompanionEnvelope<T>.self,from:data), envelope.ok, let value = envelope.result else { throw ModelFailure(message:"Telegram отклонил запрос. Проверь токен; этот бот должен использоваться только Барбосом.") }
            return value
        } catch is CancellationError { throw CancellationError() }
        catch { throw ModelFailure(message:"Канал Telegram недоступен. Проверь интернет, токен и отсутствие другого подключения к этому боту.") }
    }
    func connect() {
        stop()
        let token = tokenDraft.trimmingCharacters(in:.whitespacesAndNewlines)
        guard token.range(of:#"^[0-9]+:[A-Za-z0-9_-]{20,}$"#,options:.regularExpression) != nil else { status = "Вставь токен нового бота из @BotFather."; return }
        secret = CompanionSecret(token:token); paired = false; tokenDraft = ""
        pairingCode = UUID().uuidString.replacingOccurrences(of:"-",with:"")
        pairingExpires = Date().addingTimeInterval(300)
        do { try save() } catch { status = error.localizedDescription; return }
        let current = generation
        task = Task {
            do {
                let user: CompanionUser = try await api("getMe")
                guard current == generation, !Task.isCancelled, let name = user.username else { return }
                pairingLink = "https://t.me/\(name)?start=\(pairingCode)"
                enabled = true; status = "Открой эту ссылку на своём iPhone и нажми Start. Ссылка действует пять минут."
                await loop(current)
            } catch { if current == generation { status = error.localizedDescription } }
        }
    }
    func resume() {
        guard secret.enabled, secret.owner != nil else { return }
        enabled = true; let current = generation
        task = Task { await loop(current) }
    }
    func stop() {
        generation = UUID(); task?.cancel(); task = nil; enabled = false; pairingLink = ""; pairingCode = ""; secret.enabled = false
        do { try save() } catch { status = error.localizedDescription; return }
        status = "Связь с телефоном остановлена."
    }
    func startSaved() {
        guard secret.owner != nil else { status = "Сначала подключи iPhone по ссылке."; return }
        stop(); secret.enabled = true
        do { try save(); resume() } catch { status = error.localizedDescription }
    }
    func send(_ text: String) async {
        guard enabled, let owner = secret.owner else { return }
        do { let _: CompanionSent = try await api("sendMessage",["chat_id":owner,"text":String(text.prefix(4000))]); status = "Telegram подтвердил отправку на телефон." }
        catch { status = "Отправка не подтверждена. Проверь чат перед повтором." }
    }
    func alert(_ text: String) { guard alerts, enabled, paired else { return }; Task { await send(text) } }
    private func loop(_ current: UUID) async {
        while !Task.isCancelled && current == generation {
            if secret.owner == nil && Date() >= pairingExpires { stop(); status = "Ссылка истекла. Вставь токен и создай новую ссылку."; return }
            do {
                let updates: [CompanionUpdate] = try await api("getUpdates",["offset":secret.offset,"timeout":0,"allowed_updates":["message"]])
                for update in updates.sorted(by: { $0.update_id < $1.update_id }) {
                    guard current == generation, !Task.isCancelled else { return }
                    guard update.update_id >= secret.offset else { continue }
                    secret.offset = max(secret.offset,update.update_id+1)
                    try save() // At most once: persist before executing any command.
                    guard let message = update.message else { continue }
                    if secret.owner == nil {
                        guard Date() < pairingExpires, !pairingCode.isEmpty, message.text == "/start " + pairingCode, CompanionPolicy.accepts(message,owner:message.chat.id) else { continue }
                        secret.owner = message.chat.id; secret.enabled = true; try save(); paired = true; pairingCode = ""; pairingLink = ""
                        await send("Арс, телефон подключён. Напиши «задачи», «планы на завтра», «запиши заметку …» или «напомни завтра в 18:00 …». Голос вводи микрофоном клавиатуры iPhone. /help — помощь.")
                    } else if let owner = secret.owner, CompanionPolicy.accepts(message,owner:owner) {
                        guard let text = message.text else { await send("Пока принимаю текст. Для голоса нажми микрофон клавиатуры iPhone: он превратит речь в текст. Аудиосообщения здесь не распознаются."); continue }
                        if text == "/start" || text == "/help" || text == "/settings" { await send("Команды: задачи; планы на завтра; запиши заметку …; запомни …; напомни завтра в 18:00 … . Напоминания включаются на Mac → Мой iPhone. Для отключения нажми там «Остановить связь»."); continue }
                        let response = await onCommand?(String(text.prefix(2000))) ?? "Барбос ещё запускается."
                        guard current == generation else { return }; await send(response)
                    }
                }
            } catch { guard current == generation else { return }; status = error.localizedDescription }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
        }
    }
}
