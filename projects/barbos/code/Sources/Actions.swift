import Foundation
#if os(macOS)
import AppKit
import ServiceManagement
#endif

extension Assistant {
    func rememberAction(_ title: String, detail: String, succeeded: Bool) {
        guard data.preferences.rememberActions != false else { return }
        var entries = data.actions ?? []; entries.append(ActionEntry(title: title, detail: detail, succeeded: succeeded)); data.actions = Array(entries.suffix(1000)); persist()
    }
    func actionSummary() -> String {
        let entries = Array((data.actions ?? []).suffix(8))
        return entries.isEmpty ? "Журнал действий пока пуст." : entries.map { "\(Dates.label($0.date)): \($0.title) — \($0.succeeded ? "выполнено" : "не выполнено"). \($0.detail)" }.joined(separator: "\n")
    }
    func clearActions() { data.actions = []; persist() }
    func openApplication(_ name: String) {
        #if os(macOS)
        let key = name.lowercased()
        if key == "браузер" { openApplication(data.preferences.browser == "chrome" ? "chrome" : "safari"); return }
        let apps: [String:(String, String)] = [
            "тг":("ru.keepcoder.Telegram","Telegram"), "телеграм":("ru.keepcoder.Telegram","Telegram"), "телеграмм":("ru.keepcoder.Telegram","Telegram"), "telegram":("ru.keepcoder.Telegram","Telegram"),
            "сафари":("com.apple.Safari","Safari"),"safari":("com.apple.Safari","Safari"),"хром":("com.google.Chrome","Google Chrome"),"chrome":("com.google.Chrome","Google Chrome"),"заметки":("com.apple.Notes","Notes"),"notes":("com.apple.Notes","Notes")]
        guard let app = apps[key] else { say("Не знаю это приложение."); return }
        let direct = ["/Applications/\(app.1).app", FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/\(app.1).app").path].first { FileManager.default.fileExists(atPath: $0) }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.0) ?? direct.map({ URL(fileURLWithPath: $0) }) else {
            rememberAction("Открыть \(app.1)", detail: "Приложение не найдено", succeeded: false); say("Приложение \(app.1) не найдено на Mac."); return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { running, error in
            Task { @MainActor in
                let ok = running != nil && error == nil
                self.rememberAction("Открыть \(app.1)", detail: ok ? "macOS подтвердила запуск" : (error?.localizedDescription ?? "Запуск не подтверждён"), succeeded: ok)
                self.say(ok ? "Открыл \(app.1)." : "Не удалось открыть \(app.1): \(error?.localizedDescription ?? "нет подтверждения запуска").")
            }
        }
        #else
        if ["тг", "телеграм", "телеграмм", "telegram"].contains(name.lowercased()) { openURL(URL(string: "tg://")!) } else { say("Эта команда открытия предназначена для Mac.") }
        #endif
    }
    @discardableResult func saveNote(id: UUID? = nil, title: String, text: String) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { say("Продиктуй текст заметки."); return false }
        let original = data.notes
        var notes = data.notes ?? []
        if let id, let i = notes.firstIndex(where: { $0.id == id }) { notes[i].title = title; notes[i].text = text; notes[i].updated = Date() }
        else { notes.append(BarbosNote(title: title.isEmpty ? String(text.prefix(60)) : title, text: text)) }
        data.notes = notes
        guard persist() else { data.notes = original; say(storageError ?? "Не удалось сохранить заметку."); return false }
        rememberAction("Сохранить заметку", detail: title.isEmpty ? String(text.prefix(60)) : title, succeeded: true); say("Заметка сохранена в Барбосе."); return true
    }
    func deleteNote(_ id: UUID) { let original = data.notes; data.notes?.removeAll { $0.id == id }; if !persist() { data.notes = original } }
    func work() {
        section = "Голос"; handsFree = true; voiceConversation = true
        let tasks = data.items.filter { $0.kind == .task && $0.status != .done }.sorted { $0.date < $1.date }
        let summary = tasks.isEmpty ? "В задачах пока пусто. Скажи, что нужно сделать первым." : "Начнём с ближайших дел: " + tasks.prefix(3).map(\.title).joined(separator: "; ") + ". Что делаем первым?"
        rememberAction("Начать работу", detail: "Открыт голосовой сеанс и показаны ближайшие задачи", succeeded: true)
        say("Погнали, Арс. " + summary, forceVoice: true)
    }
    func startCall(_ number: String) {
        let clean = number.filter { !$0.isWhitespace && !"()-".contains($0) }
        guard clean.range(of: #"^\+?[0-9]{7,15}$"#, options: .regularExpression) != nil else { say("Назови номер с кодом страны, например «позвони плюс 998…». Голосом номер лучше произнести цифрами; можно ввести +998… текстом."); return }
        guard let url = URL(string: "tel:" + clean) else { return }
        #if os(macOS)
        let ok = NSWorkspace.shared.open(url)
        rememberAction("Открыть вызов", detail: ok ? "Номер \(clean); вызов ещё не подтверждён системой" : "Не найден обработчик телефонных вызовов", succeeded: ok)
        say(ok ? "Открыл системное окно звонка на \(clean). Для сотового вызова на Mac должны быть настроены звонки через iPhone; система может попросить подтверждение." : "На Mac не удалось открыть телефонный вызов. Проверь FaceTime и звонки через iPhone.")
        #else
        openURL(url)
        #endif
    }
    func registerLoginItem() {
        #if os(macOS)
        do { try SMAppService.mainApp.register(); say(SMAppService.mainApp.status == .enabled ? "Барбос будет запускаться при входе в Mac." : "Подтверди запуск Барбоса в настройках Mac: Основные → Объекты входа.") }
        catch { say("Не удалось включить запуск при входе: \(error.localizedDescription)") }
        #endif
    }
    func exportNote(_ note: BarbosNote) {
        #if os(macOS)
        Task {
            do {
                let result = try await Task.detached {
                    let process = Process(); let pipe = Pipe()
                    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                    let script = "on run argv\ntell application \"Notes\"\nmake new note with properties {name:item 1 of argv, body:item 2 of argv}\nend tell\nreturn \"ok\"\nend run"
                    let html = note.text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\n", with: "<br>")
                    process.arguments = ["-e", script, note.title, html]; process.standardOutput = pipe; process.standardError = pipe
                    try process.run(); let output = pipe.fileHandleForReading.readDataToEndOfFile(); process.waitUntilExit()
                    guard process.terminationStatus == 0 else { throw ModelFailure(message: "Apple Notes не принял запись. Разреши Барбосу управление Notes в настройках конфиденциальности → Автоматизация.") }
                    return String(data: output, encoding: .utf8) ?? ""
                }.value
                guard result.trimmingCharacters(in: .whitespacesAndNewlines) == "ok" else { throw ModelFailure(message: "Notes не подтвердил создание заметки.") }
                rememberAction("Экспорт в Apple Notes", detail: note.title, succeeded: true); say("Создал заметку в Apple Notes.")
            } catch { rememberAction("Экспорт в Apple Notes", detail: error.localizedDescription, succeeded: false); say(error.localizedDescription) }
        }
        #else
        say("Экспорт в Apple Notes пока доступен только на Mac.")
        #endif
    }
}
