import SwiftUI

struct CompanionView: View {
    @ObservedObject var a: Assistant
    @ObservedObject var connection: CompanionConnection
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            Label("Барбос в кармане",systemImage:"iphone.radiowaves.left.and.right").font(.title2.bold())
            Text("Приложение работает на Mac. Бесплатный канал в Telegram передаёт сообщения на iPhone и принимает твои команды. iCloud и сервер не нужны.")
            Text("1. В Telegram открой @BotFather → /newbot. Создай отдельного бота, например «Барбос Арса». Его username должен заканчиваться на bot.")
            Link("Открыть настоящего BotFather",destination:URL(string:"https://t.me/BotFather")!)
            Text("2. Вставь выданный токен сюда. Токен хранится только в Keychain Mac, не отправляй его людям.")
            SecureField("Токен от BotFather",text:$connection.tokenDraft)
            Button("Создать ссылку подключения") { connection.connect() }.disabled(connection.tokenDraft.isEmpty)
            if !connection.pairingLink.isEmpty {
                Text("3. Скопируй ссылку на свой iPhone, открой её в Telegram и нажми Start. Не делись ссылкой: она подключает владельца.")
                Text(connection.pairingLink).textSelection(.enabled).font(.callout)
                Link("Открыть ссылку на этом устройстве",destination:URL(string:connection.pairingLink)!)
            }
            Label(connection.paired ? "Телефон привязан" : "Телефон ещё не привязан",systemImage:connection.paired ? "checkmark.shield" : "iphone")
            HStack {
                Button("Включить сохранённое подключение") { connection.startSaved() }.disabled(!connection.paired || connection.enabled)
                Button("Остановить связь") { connection.stop() }.disabled(!connection.enabled)
                Button("Написать мне проверку") { Task { await connection.send("Арс, Барбос на связи. Это проверка сообщений на iPhone.") } }.disabled(!connection.enabled || !connection.paired)
            }
            Toggle("Присылать напоминания и вечерний обзор на iPhone",isOn:Binding(get:{ a.data.preferences.companionAlerts == true },set:{ a.data.preferences.companionAlerts = $0; connection.alerts = $0; a.persist() }))
            if !a.data.preferences.proactive { Button("Разрешить инициативные напоминания") { a.data.preferences.proactive = true; a.settingsChanged() } }
            Text(connection.status).foregroundStyle(.cyan).textSelection(.enabled)
            Divider()
            Text("Проверь с телефона: «запиши заметку купить тетрадь», затем «напомни через 2 минуты проверить ДЗ». Для речи используй микрофон клавиатуры iPhone. Аудиосообщения пока не распознаются.")
            Text("Включи уведомления Telegram для этого чата на iPhone. Mac должен быть включён, подключён к интернету, а Барбос запущен. При выключенном Mac ответы и новые напоминания не отправляются. Telegram обрабатывает переданные сообщения; вся память автоматически туда не выгружается.").font(.caption).foregroundStyle(.secondary)
            Text("Новые звонки в этой версии отключены. Ранее назначенные звонки Twilio отменяй в старом сервисе или его панели отдельно.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).background(.regularMaterial,in:RoundedRectangle(cornerRadius:20))
    }
}
extension Assistant {
    func receiveCompanion(_ raw: String) async -> String {
        guard !busy, !listening || wakeStandby, !voice.isSpeaking else { return "Сейчас выполняю поручение на Mac. Повтори, когда освобожусь." }
        let text = CommandText.clean(raw)
        switch Intent.parse(text,now:Date()) {
        case .tasks: return taskSummary()
        case .plans(let tomorrow):
            let day = Dates.calendar.startOfDay(for:Date()).addingTimeInterval(tomorrow ? 86400 : 0)
            let items = data.items.filter { Dates.calendar.isDate($0.date,inSameDayAs:day) && $0.status != .done }.sorted { $0.date < $1.date }
            return items.isEmpty ? "На этот день в Барбосе ничего нет. Apple Calendar загружается отдельно на Mac." : items.map { "\(Dates.label($0.date)): \($0.title)" }.joined(separator:"\n")
        case .note(let value): saveNote(title:String(value.prefix(60)),text:value); return reply
        case .memory(let value): return saveFact(title:"С телефона",value:value) ? "Запомнил. Изменить можно на Mac → Память." : "Не удалось сохранить память."
        case .remind(let title,let date): addLocal(title:title,date:date,kind:.task); return reply
        case .alarm(let date): addLocal(title:"Пора вставать",date:date,kind:.alarm); return reply
        case .needsTime: return "Добавь время в эту же команду: «напомни завтра в 18:00 проверить ДЗ»."
        case .chat:
            guard data.preferences.provider == "ollama", let host = URL(string:data.preferences.endpoint)?.host, ["localhost","127.0.0.1","::1"].contains(host) else { return "Для свободных ответов без оплаты API подключи локальную Ollama на Mac. Задачи, заметки и напоминания уже доступны без модели." }
            busy = true; defer { busy = false }
            do { return try await ModelClient.respond(preferences:data.preferences,lines:[ChatLine(role:"user",text:text)],facts:data.facts,onEvent:{ _,_ in }) }
            catch { return "Локальная модель не ответила. Проверь Ollama на Mac." }
        default: return "С телефона доступны задачи, планы, заметки, память и напоминания. Управление приложениями и отправку другим людям используй на Mac."
        }
    }
}
