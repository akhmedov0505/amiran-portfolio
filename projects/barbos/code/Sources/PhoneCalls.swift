import Foundation
import Security
import Combine
#if os(macOS)
import AppKit
#endif

struct PhoneVault {
    static func read() throws -> PhoneCredentials {
        var result: CFTypeRef?
        let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"local.ars.barbos.phone", kSecAttrAccount as String:"backend", kSecReturnData as String:true]
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return PhoneCredentials() }
        guard status == errSecSuccess, let bytes = result as? Data else { throw ModelFailure(message:"Нет доступа к настройке телефонии в Keychain.") }
        return try JSONDecoder().decode(PhoneCredentials.self, from: bytes)
    }
    static func save(_ value: PhoneCredentials) throws {
        let data = try JSONEncoder().encode(value)
        let query: [String:Any] = [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:"local.ars.barbos.phone", kSecAttrAccount as String:"backend"]
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String:data] as CFDictionary)
        if status == errSecItemNotFound { var add = query; add[kSecValueData as String] = data; add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly; guard SecItemAdd(add as CFDictionary,nil) == errSecSuccess else { throw ModelFailure(message:"Не удалось сохранить телефонию в Keychain.") } }
        else if status != errSecSuccess { throw ModelFailure(message:"Не удалось обновить настройку телефонии.") }
    }
}
@MainActor final class PhoneConnection: ObservableObject {
    @Published var endpoint = "http://127.0.0.1:8791"
    @Published var tokenDraft = ""
    @Published var status = "Телефония не подключена. Реальных звонков ещё не было."
    @Published var jobs: [PhoneJob] = []
    @Published var busy = false
    @Published var health: PhoneHealth?
    private var credentials = PhoneCredentials()
    private var canSave = true
    init() { do { credentials = try PhoneVault.read(); endpoint = credentials.endpoint } catch { canSave = false; status = error.localizedDescription } }
    func save() {
        guard canSave, !busy else { return }
        do {
            _ = try PhoneAPI.base(endpoint)
            let candidate = PhoneCredentials(endpoint:endpoint, token:tokenDraft.isEmpty ? credentials.token : tokenDraft)
            guard candidate.token.count >= 32 else { throw ModelFailure(message:"Вставь BARBOS_PHONE_API_TOKEN из настройки сервиса.") }
            try PhoneVault.save(candidate); credentials = candidate; tokenDraft = ""; health = nil; status = "Адрес и токен сохранены. Теперь проверь сервис."
        } catch { status = error.localizedDescription }
    }
    func check() {
        guard !busy else { return }; busy = true
        Task { defer { busy = false }; do { health = try await PhoneAPI.call("api/health", credentials:credentials); status = health!.message; try await loadJobs() } catch { status = "Сервис недоступен: " + error.localizedDescription } }
    }
    func loadJobs() async throws {
        struct List: Decodable { var jobs: [PhoneJob] }
        let list: List = try await PhoneAPI.call("api/alarms", credentials:credentials); jobs = list.jobs
    }
    func setPermission(_ enabled: Bool) async throws {
        struct Reply: Decodable { var ok: Bool; var enabled: Bool }
        let body = try JSONSerialization.data(withJSONObject:["enabled":enabled])
        let result: Reply = try await PhoneAPI.call("api/permission",credentials:credentials,body:body)
        guard result.ok && result.enabled == enabled else { throw ModelFailure(message:"Сервис не подтвердил разрешение звонков.") }
        health = try await PhoneAPI.call("api/health",credentials:credentials)
        try await loadJobs()
    }
    func schedule(date: Date, title: String, brief: String) async throws -> PhoneJob {
        guard !busy else { throw ModelFailure(message:"Дождись завершения предыдущего запроса телефонии.") }
        busy = true; defer { busy = false }
        let id = UUID().uuidString.lowercased()
        let body = try JSONSerialization.data(withJSONObject:["id":id, "due":date.timeIntervalSince1970, "title":String(title.prefix(160)), "brief":String(brief.prefix(1000))])
        let job: PhoneJob = try await PhoneAPI.call("api/alarms",credentials:credentials,body:body)
        if !jobs.contains(where: { $0.id == job.id }) { jobs.insert(job,at:0) }
        status = "Задание сохранено на сервисе. Факт доставки проверяется по Call SID/статусу после отправки."
        return job
    }
    func cancel(_ id: String) {
        guard UUID(uuidString:id) != nil, !busy else { return }; busy = true
        Task { defer { busy = false }; do {
            struct Reply: Decodable { var ok: Bool }
            let result: Reply = try await PhoneAPI.call("api/alarms/\(id)/cancel",credentials:credentials,body:Data("{}".utf8))
            guard result.ok else { throw ModelFailure(message:"Отмена не подтверждена.") }; try await loadJobs(); status = "Будущий звонок отменён."
        } catch { status = error.localizedDescription } }
    }
    func localScript(_ name: String) {
        #if os(macOS)
        guard ["setup-phone.command","start-phone.command"].contains(name), let url = Bundle.main.resourceURL?.appendingPathComponent("Phone/"+name) else { return }
        if !NSWorkspace.shared.open(url) { status = "Открой скрипт вручную из папки Phone рядом с установщиком." }
        #endif
    }
}
extension Assistant {
    func phonePermission(_ enabled: Bool, announce: Bool = false) {
        guard !phone.busy else {
            if !enabled { data.preferences.phoneCallsAllowed = false; persist() }
            phone.status = "Предыдущий запрос ещё выполняется. Новые запросы с этого Mac отключены при отмене; отмена заданий на сервисе пока не подтверждена. Дождись завершения и повтори отмену."
            if announce { say(phone.status) }; return
        }; phone.busy = true
        if !enabled { data.preferences.phoneCallsAllowed = false; persist() }
        Task {
            defer { phone.busy = false }
            do {
                try await phone.setPermission(enabled); data.preferences.phoneCallsAllowed = enabled; persist()
                phone.status = enabled ? "Новые платные звонки разрешены на настроенный собственный номер." : "Будущие звонки отменены. Уже переданный провайдеру вызов может потребовать завершения на телефоне."
                if announce { say(phone.status) }
            } catch {
                phone.status = error.localizedDescription + (enabled ? " Разрешение не включено." : " На этом Mac новые запросы отключены; отмена ранее назначенных на сервере не подтверждена.")
                if announce { say(phone.status) }
            }
        }
    }
    func schedulePhoneWake(_ date: Date, test: Bool = false) {
        guard data.preferences.phoneCallsAllowed == true else { say("Открой раздел «Телефон»: настрой сервис и разреши платные звонки на свой номер."); return }
        guard date > Date() else { say("Выбери будущее время звонка."); return }
        let list = data.items.filter { [.event,.task].contains($0.kind) && $0.status != .done && Dates.calendar.isDate($0.date,inSameDayAs:date) }.sorted { $0.date < $1.date }
        let brief = list.prefix(5).map { "\(Dates.label($0.date)): \($0.title)" }.joined(separator:"; ")
        Task {
            do {
                let job = try await phone.schedule(date:date,title:test ? "Это проверка звонка на твой телефон" : "Пора вставать",brief:brief)
                rememberAction("Назначить телефонный звонок",detail:"\(Dates.label(job.date)); задание \(job.id)",succeeded:true)
                say("Звонок назначен на сервисе на \(Dates.label(job.date)). Доставка на телефон ещё не подтверждена.")
            } catch { rememberAction("Назначить телефонный звонок",detail:error.localizedDescription,succeeded:false); say(error.localizedDescription) }
        }
    }
}
