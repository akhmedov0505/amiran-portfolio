import Foundation
import Security
import Combine

struct TelegramCredentials: Codable {
    var apiID = ""; var apiHash = ""; var phone = ""; var session = ""; var codeHash = ""
}
struct SecretStore {
    static let service = "local.ars.barbos.telegram"
    static func read() throws -> TelegramCredentials {
        let query: [String: Any] = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:service, kSecAttrAccount as String:"session", kSecReturnData as String:true]
        var value: CFTypeRef?; let status = SecItemCopyMatching(query as CFDictionary, &value)
        if status == errSecItemNotFound { return TelegramCredentials() }
        guard status == errSecSuccess, let data = value as? Data else { throw ModelFailure(message: "Нет доступа к связке ключей Telegram (\(status)).") }
        return try JSONDecoder().decode(TelegramCredentials.self, from: data)
    }
    static func write(_ value: TelegramCredentials) throws {
        let data = try JSONEncoder().encode(value)
        let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:service, kSecAttrAccount as String:"session"]
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String:data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query; add[kSecValueData as String] = data; add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw ModelFailure(message: "Не удалось сохранить Telegram в связке ключей.") }
        } else if status != errSecSuccess { throw ModelFailure(message: "Не удалось обновить связку ключей Telegram.") }
    }
    static func remove() throws {
        let result = SecItemDelete([kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:service, kSecAttrAccount as String:"session"] as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw ModelFailure(message: "Не удалось удалить сессию из связки ключей.") }
    }
}
struct TelegramReply: Decodable {
    var ok: Bool; var message: String?; var error: String?; var session: String?
    var phone_code_hash: String?; var needs_password: Bool?; var authorized: Bool?; var message_id: Int?
}
struct TelegramBridge {
    static func request(_ payload: [String:String]) async throws -> TelegramReply {
        #if os(macOS)
        let data = try JSONEncoder().encode(payload)
        return try await Task.detached {
            let python = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Barbos/telegram-venv/bin/python")
            guard FileManager.default.isExecutableFile(atPath: python.path), let resource = Bundle.main.resourceURL?.appendingPathComponent("Telegram/bridge.py"), FileManager.default.fileExists(atPath: resource.path) else { throw ModelFailure(message: "Нужно установить модуль Telegram: запусти setup-telegram.sh из папки Барбоса.") }
            let process = Process(); let input = Pipe(); let output = Pipe()
            process.executableURL = python; process.arguments = [resource.path]
            process.standardInput = input; process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 55, execute: timeout)
            input.fileHandleForWriting.write(data + Data([10])); try? input.fileHandleForWriting.close()
            let result = output.fileHandleForReading.readDataToEndOfFile(); process.waitUntilExit(); timeout.cancel()
            guard process.terminationStatus == 0 else { throw ModelFailure(message: "Модуль Telegram не завершил запрос. Доставка не подтверждена, проверь чат перед повтором.") }
            return try JSONDecoder().decode(TelegramReply.self, from: result)
        }.value
        #else
        throw ModelFailure(message: "Подключение Telegram пока предназначено для Mac.")
        #endif
    }
}
@MainActor final class TelegramConnection: ObservableObject {
    @Published var apiID = ""
    @Published var apiHash = ""
    @Published var phone = ""
    @Published var code = ""
    @Published var password = ""
    @Published var busy = false
    @Published var authorized = false
    @Published var needsPassword = false
    @Published var status = "Telegram не проверен. Для открытия приложения вход в API не требуется."
    private var credentials = TelegramCredentials()
    private var canSave = true
    init() {
        do { credentials = try SecretStore.read(); apiID = credentials.apiID; apiHash = credentials.apiHash; phone = credentials.phone }
        catch { canSave = false; status = error.localizedDescription }
    }
    private func payload(_ action: String) -> [String:String] {
        ["action":action, "api_id":credentials.apiID, "api_hash":credentials.apiHash, "phone":credentials.phone, "session":credentials.session, "phone_code_hash":credentials.codeHash]
    }
    func installModule() {
        #if os(macOS)
        guard !busy else { return }; busy = true; status = "Устанавливаю Telethon…"
        Task {
            defer { busy = false }
            do {
                try await Task.detached {
                    guard let script = Bundle.main.resourceURL?.appendingPathComponent("Telegram/setup-telegram.sh") else { throw ModelFailure(message: "Установщик не найден.") }
                    let process = Process(); process.executableURL = URL(fileURLWithPath: "/bin/zsh"); process.arguments = [script.path]
                    process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
                    try process.run()
                    let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }; DispatchQueue.global().asyncAfter(deadline: .now()+120, execute: timeout)
                    process.waitUntilExit(); timeout.cancel()
                    guard process.terminationStatus == 0 else { throw ModelFailure(message: "Не удалось загрузить модуль. Проверь интернет; можно запустить setup-telegram.sh в Терминале, чтобы увидеть подробности.") }
                }.value
                status = "Модуль Telegram установлен. Теперь можно выполнить вход."
            } catch { status = error.localizedDescription }
        }
        #else
        status = "Модуль предназначен для Mac."
        #endif
    }
    func run(_ action: String) {
        guard !busy, canSave else { return }
        if action == "request_code" {
            guard Int(apiID) != nil, apiHash.range(of: #"^[a-fA-F0-9]{32}$"#, options: .regularExpression) != nil else { status = "Введи свой API ID и 32-символьный API hash из my.telegram.org."; return }
            credentials = TelegramCredentials(apiID: apiID, apiHash: apiHash, phone: phone); authorized = false; needsPassword = false
        }
        var request = payload(action); request["code"] = code; request["password"] = password
        code = ""; password = ""; busy = true
        Task {
            defer { busy = false }
            do {
                let reply = try await TelegramBridge.request(request)
                guard reply.ok else { throw ModelFailure(message: reply.error ?? "Ошибка подключения Telegram") }
                if let session = reply.session { credentials.session = session }
                if let hash = reply.phone_code_hash { credentials.codeHash = hash }
                if action == "logout" { try SecretStore.remove(); credentials = TelegramCredentials(); authorized = false; needsPassword = false; apiID = ""; apiHash = ""; phone = "" }
                else { try SecretStore.write(credentials); if let value = reply.authorized { authorized = value }; needsPassword = reply.needs_password ?? false }
                status = reply.message ?? "Готово"
            } catch { status = error.localizedDescription }
        }
    }
    func send(to recipient: String, text: String) async throws -> Int {
        guard !busy else { throw ModelFailure(message: "Telegram занят предыдущим запросом. Новое сообщение не отправлено.") }
        guard TelegramRecipient.resolve(recipient, aliases: []) != nil else { throw ModelFailure(message: "Нужен точный @username получателя.") }
        busy = true; defer { busy = false }
        var request = payload("send"); request["recipient"] = recipient; request["text"] = text
        let reply = try await TelegramBridge.request(request)
        guard reply.ok, let id = reply.message_id else { throw ModelFailure(message: reply.error ?? "Доставка не подтверждена. Проверь чат перед повтором.") }
        authorized = true; status = reply.message ?? "Отправлено"; return id
    }
}
extension Assistant {
    func sendTelegram(to name: String, text: String) {
        guard let username = TelegramRecipient.resolve(name, aliases: data.telegramAliases ?? []) else { say("Нужен точный @username или однозначное имя из раздела Telegram. Добавь там, например, «Гинаре» → её @username, чтобы не ошибиться адресатом."); return }
        busy = true
        Task {
            defer { busy = false }
            do { let id = try await telegram.send(to: username, text: text); rememberAction("Отправить в Telegram", detail: "\(username), Telegram подтвердил сообщение №\(id)", succeeded: true); say(username == "me" ? "Отправил в твоё Избранное." : "Отправил \(username).") }
            catch { rememberAction("Отправить в Telegram", detail: error.localizedDescription, succeeded: false); say(error.localizedDescription) }
        }
    }
    func saveTelegramAlias(name: String, username: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, TelegramRecipient.resolve(username, aliases: []) != nil else { say("Введи имя и точный @username."); return }
        var aliases = data.telegramAliases ?? []
        if let i = aliases.firstIndex(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) { aliases[i].username = username }
        else { aliases.append(TelegramAlias(name: clean, username: username)) }
        data.telegramAliases = aliases; if persist() { say("Сохранил имя получателя.") }
    }
}
