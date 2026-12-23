import SwiftUI
#if os(macOS)
import AppKit
#endif

#if os(macOS)
struct BarbosMenu: View {
    @ObservedObject var a: Assistant
    @Environment(\.openWindow) private var openWindow
    func show(_ section: String) { a.section = section; a.refresh(); openWindow(id: "main"); NSApp.activate(ignoringOtherApps: true) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Image(systemName: "pawprint.fill").font(.title).foregroundStyle(.blue); VStack(alignment: .leading) { Text("Барбос " + BuildInfo.version).font(.title3.bold()); Text(a.busy ? "Выполняю поручение" : a.listening ? (a.wakeStandby ? "Жду обращения" : "Слушаю") : "На связи, Арс").font(.caption).foregroundStyle(.secondary) }; Spacer() }
            Text(a.reply).font(.callout).lineLimit(4).textSelection(.enabled)
            Toggle("Отклик на «Барбос»", isOn: Binding(get: { a.data.preferences.wakeEnabled == true }, set: { a.setWakeEnabled($0) }))
            if a.data.preferences.wakeEnabled == true { Text(a.wakeStatus).font(.caption).foregroundStyle(.secondary) }
            HStack { Button("Работать") { show("Голос"); a.work() }; Button("Открыть ТГ") { a.openApplication("telegram") } }
            Divider()
            HStack { Button("Задачи") { show("Задачи") }; Button("Заметки") { show("Заметки") }; Button("Окно") { show("Главная") } }
            Button { show("Мой iPhone") } label: { Label("Мой iPhone · сообщения",systemImage:"iphone.radiowaves.left.and.right") }
            Button("Настройки и подключения") { show("Настройки") }
            Button("Остановить микрофон") { a.setVoiceSession(false); a.setWakeEnabled(false) }
            Button("Завершить Барбоса", role: .destructive) { a.stopListening(); NSApp.terminate(nil) }
        }.padding(22).frame(width: 350).background(LinearGradient(colors:[Color(red:0.025,green:0.055,blue:0.10),Color(red:0.04,green:0.09,blue:0.15)],startPoint:.topLeading,endPoint:.bottomTrailing)).preferredColorScheme(.dark).tint(.cyan)
    }
}
#endif

struct TelegramSettingsView: View {
    @ObservedObject var connection: TelegramConnection
    @ObservedObject var assistant: Assistant
    @State private var aliasName = ""
    @State private var aliasUsername = ""
    @State private var help = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Твой личный Telegram", systemImage: "paperplane.fill").font(.title2.bold())
            Button("Пошаговая инструкция голосовых команд") { help = true }
            Text("Открытие Telegram работает без API. Для отправки от твоего имени подключи собственную сессию здесь.").foregroundStyle(.secondary)
            Button("Открыть Telegram на Mac") { assistant.openApplication("telegram") }
            Button("Установить модуль Telegram") { connection.installModule() }.disabled(connection.busy)
            TextField("API ID", text: $connection.apiID)
            SecureField("API hash", text: $connection.apiHash)
            TextField("Номер: +998…", text: $connection.phone)
            Button("Получить свои API ID и hash") { assistant.openURL(URL(string: "https://my.telegram.org/apps")!) }
            Button("Запросить код входа") { connection.run("request_code") }.disabled(connection.busy)
            SecureField("Код из Telegram", text: $connection.code)
            Button("Войти по коду") { connection.run("sign_in") }.disabled(connection.busy || connection.code.isEmpty)
            if connection.needsPassword {
                SecureField("Облачный пароль Telegram", text: $connection.password)
                Button("Подтвердить пароль") { connection.run("password") }.disabled(connection.busy || connection.password.isEmpty)
            }
            HStack { Button("Проверить подключение") { connection.run("status") }; Button("Завершить сессию Барбоса", role: .destructive) { connection.run("logout") } }.disabled(connection.busy)
            if connection.busy { ProgressView("Подключаюсь к Telegram…") }
            Button("Отправить проверку в своё Избранное") { assistant.sendTelegram(to: "себе", text: "Барбос подключён. Проверка голосовых команд.") }.disabled(connection.busy || !connection.authorized)
            Text(connection.status).textSelection(.enabled).padding().frame(maxWidth: .infinity, alignment: .leading).background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            Text("API hash и сессия хранятся в связке ключей macOS. Код и пароль не сохраняются. Это отдельная сессия: её можно отозвать в Telegram → Настройки → Устройства. Не присылай эти данные в чат.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Text("Имена для голосовых сообщений").font(.headline)
            Text("Пример команды: «Барбос, напиши Гинаре в ТГ привет, как дела». Имя должно точно совпасть с записью ниже.").font(.callout)
            TextField("Как назовёшь человека: Гинаре", text: $aliasName)
            TextField("Его точный @username", text: $aliasUsername)
            Button("Сохранить имя") { assistant.saveTelegramAlias(name: aliasName, username: aliasUsername); aliasName = ""; aliasUsername = "" }
            ForEach(assistant.data.telegramAliases ?? []) { alias in HStack { Text(alias.name); Spacer(); Text(alias.username).foregroundStyle(.secondary); Button("Удалить") { assistant.data.telegramAliases?.removeAll { $0.id == alias.id }; assistant.persist() } } }
            Text("Сообщение отправляется только по явной команде с получателем и текстом. Неоднозначные имена не угадываются. Реальные звонки через Telegram не подключены.").font(.caption).foregroundStyle(.secondary)
        }.padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        .sheet(isPresented: $help) {
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text("Telegram: шаг за шагом").font(.title2); Spacer(); Button("Закрыть") { help = false } }
                ScrollView { Text(instruction).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            }.padding(24).frame(minWidth: 360, minHeight: 450)
        }
    }
    var instruction: String {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("TELEGRAM-VOICE.md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return "Инструкция находится в ~/Barbos/TELEGRAM-VOICE.md." }; return text
    }
}

struct NotesView: View {
    @ObservedObject var a: Assistant
    @State private var title = ""
    @State private var text = ""
    @State private var editing: UUID?
    @State private var deleting: BarbosNote?
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TextField("Название заметки", text: $title).font(.title3)
            TextEditor(text: $text).frame(minHeight: 120).padding(8).background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
            HStack { Button(editing == nil ? "Создать заметку" : "Сохранить изменения") { if a.saveNote(id: editing, title: title, text: text) { title = ""; text = ""; editing = nil } }.disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if editing != nil { Button("Отмена") { editing = nil; title = ""; text = "" } }
            }
            Text("Голосом: «Барбос, запиши заметку …». Заметки сохраняются между запусками. В Apple Notes экспортируются отдельной кнопкой.").font(.caption).foregroundStyle(.secondary)
            ForEach((a.data.notes ?? []).sorted { $0.updated > $1.updated }) { note in
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Image(systemName: "note.text").foregroundStyle(.orange); Text(note.title).font(.headline); Spacer(); Text(Dates.label(note.updated)).font(.caption).foregroundStyle(.secondary) }
                    Text(note.text).textSelection(.enabled)
                    ViewThatFits { HStack { noteButtons(note) }; VStack(alignment: .leading) { noteButtons(note) } }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
        }.alert("Удалить заметку?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Удалить", role: .destructive) { if let item = deleting { a.deleteNote(item.id) }; deleting = nil }; Button("Отмена", role: .cancel) { deleting = nil }
        }
    }
    @ViewBuilder func noteButtons(_ note: BarbosNote) -> some View {
        Button("Изменить") { title = note.title; text = note.text; editing = note.id }
        #if os(macOS)
        Button("В Apple Notes") { a.exportNote(note) }
        #endif
        Button("Удалить", role: .destructive) { deleting = note }
    }
}
struct ActionJournalView: View {
    @ObservedObject var a: Assistant
    @State private var confirmClear = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle("Помнить выполненные действия и ошибки", isOn: Binding(get: { a.data.preferences.rememberActions != false }, set: { a.data.preferences.rememberActions = $0; a.persist() }))
            Text("Этот журнал сохраняется отдельно от истории разговоров. В него не записывается речь до обращения к Барбосу. Голосом: «что ты делал».").foregroundStyle(.secondary)
            ForEach(Array((a.data.actions ?? []).reversed())) { action in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: action.succeeded ? "checkmark.circle.fill" : "exclamationmark.circle.fill").foregroundStyle(action.succeeded ? Color.green : Color.orange)
                    VStack(alignment: .leading, spacing: 5) { Text(action.title).font(.headline); Text(action.detail).font(.callout).textSelection(.enabled); Text(Dates.label(action.date)).font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
            Button("Очистить журнал", role: .destructive) { confirmClear = true }
        }.alert("Удалить журнал действий?", isPresented: $confirmClear) { Button("Удалить", role: .destructive) { a.clearActions() }; Button("Отмена", role: .cancel) {} }
    }
}
