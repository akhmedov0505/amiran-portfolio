import SwiftUI

let barbosSections: [(String, String)] = [("Начать","hand.wave"),("Главная","house"),("Голос","waveform"),("Чат","bubble.left.and.bubble.right"),("Задачи","checklist"),("Календарь","calendar"),("Память","brain"),("Заметки","note.text"),("Действия","clock.arrow.circlepath"),("Telegram","paperplane"),("Мой iPhone","iphone.radiowaves.left.and.right"),("Jarvis","atom"),("Диагностика","stethoscope"),("Расписание","clock"),("Спорт","figure.soccer"),("Звонки","phone"),("Открыть","safari"),("Настройки","gearshape")]

struct ContentView: View {
    @ObservedObject var a: Assistant
    @State private var deleting: PlanItem?
    @State private var deletingFact: MemoryFact?
    @State private var moving: PlanItem?
    @State private var moveDate = Date()
    @State private var factTitle = ""
    @State private var factValue = ""
    @State private var editingFact: UUID?
    @State private var alarmDate = Date().addingTimeInterval(60)
    @State private var clearHistory = false
    var body: some View {
        NavigationSplitView {
            List {
                Section { Label("Барбос", systemImage: "pawprint.fill").font(.title2.bold()); Text("0.8.0 · На связи").font(.caption.bold()).foregroundStyle(.blue); Text("Арс · Ташкент").foregroundStyle(.secondary) }
                ForEach(barbosSections, id: \.0) { item in
                    Button { a.section = item.0; a.refresh() } label: {
                        Label(item.0, systemImage: item.1).font(.system(size:14,weight:a.section == item.0 ? .semibold : .regular)).foregroundStyle(a.section == item.0 ? Color.cyan : Color.primary).padding(.vertical, 8).padding(.horizontal,10).frame(maxWidth:.infinity,alignment:.leading).background(a.section == item.0 ? Color.cyan.opacity(0.13) : Color.clear,in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain)
                }
            }.scrollContentBackground(.hidden).background(Color(red:0.025,green:0.055,blue:0.10)).navigationTitle("Барбос 0.8")
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack { VStack(alignment: .leading) { Text(a.section).font(.largeTitle.bold()); Text("Барбос " + BuildInfo.version + " · Telegram").font(.caption.bold()).foregroundStyle(.blue); Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }; Spacer(); Image(systemName: "pawprint.fill").font(.largeTitle).foregroundStyle(LinearGradient(colors: [.blue,.cyan], startPoint: .top, endPoint: .bottom)) }
                    if let error = a.storageError { Text(error).foregroundStyle(.red).textSelection(.enabled) }
                    if let id = a.alarmID { alarmCard(id) }
                    switch a.section {
                    case "Начать": SetupView(a: a, output: a.voice)
                    case "Главная": dashboard
                    case "Чат", "Голос": conversation
                    case "Задачи": tasks
                    case "Календарь": calendar
                    case "Память": memory
                    case "Заметки": NotesView(a: a)
                    case "Действия": ActionJournalView(a: a)
                    case "Telegram": TelegramSettingsView(connection: a.telegram, assistant: a)
                    case "Мой iPhone": CompanionView(a:a,connection:a.companion)
                    case "Jarvis": JarvisSettingsView(a: a, connection: a.jarvis)
                    case "Диагностика": DiagnosticsView(a: a, output: a.voice)
                    case "Настройки": settings
                    default: legacy
                    }
                    if !["Чат", "Голос"].contains(a.section) { Text(a.reply).textSelection(.enabled).padding().frame(maxWidth: .infinity, alignment: .leading).background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 16)) }
                }.padding(24).frame(maxWidth: 980, alignment: .leading).frame(maxWidth: .infinity)
            }.navigationTitle(a.section).background(LinearGradient(colors: [Color(red:0.025,green:0.055,blue:0.10), Color(red:0.04,green:0.09,blue:0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .preferredColorScheme(.dark)
        .tint(.cyan)
        .onOpenURL { url in
            guard url.scheme == "barbos" else { return }
            a.section = ["voice":"Голос", "chat":"Чат", "tasks":"Задачи", "memory":"Память"][url.host ?? ""] ?? "Главная"
        }
        .onChange(of: a.section) { _, value in if value != "Голос" && a.handsFree { a.setVoiceSession(false) } }
        .onChange(of: a.data.preferences) { _, _ in a.settingsChanged() }
        .alert("Удалить запись?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Удалить", role: .destructive) { if let item = deleting { a.removeItem(item) }; deleting = nil }
            Button("Отмена", role: .cancel) { deleting = nil }
        } message: { Text("Если запись связана с Apple, она будет удалена и там.") }
        .alert("Удалить факт из памяти?", isPresented: Binding(get: { deletingFact != nil }, set: { if !$0 { deletingFact = nil } })) {
            Button("Удалить", role: .destructive) { if let item = deletingFact { a.removeFact(item.id) }; deletingFact = nil }; Button("Отмена", role: .cancel) { deletingFact = nil }
        }
        .alert("Есть пересечение событий", isPresented: Binding(get: { a.proposedEvent != nil }, set: { if !$0 { a.proposedEvent = nil } })) {
            Button("Всё равно создать") { if let item = a.proposedEvent { a.saveEvent(item) }; a.proposedEvent = nil }; Button("Отмена", role: .cancel) { a.proposedEvent = nil }
        } message: { Text("Это время занято в календаре Барбоса. Можно отменить и выбрать другое время.") }
        .alert("Удалить историю?", isPresented: $clearHistory) {
            Button("Удалить", role: .destructive) { a.clearHistory() }; Button("Отмена", role: .cancel) {}
        } message: { Text("Удаляется локальная история. Запросы, ранее отправленные провайдеру модели, этим не удаляются.") }
        .sheet(item: $moving) { item in
            VStack(spacing: 20) { Text("Перенести: \(item.title)").font(.title2); DatePicker("Новое время", selection: $moveDate); HStack { Button("Отмена") { moving = nil }; Button("Сохранить") { a.moveItem(item, to: moveDate); moving = nil } } }.padding(30)
        }
    }
    var subtitle: String {
        switch a.section {
        case "Память": return "Ты управляешь тем, что Барбос запоминает"
        case "Голос": return "Русский и английский · можно остановить ответ и заговорить"
        case "Спорт": return "Цель: основа «Локо» и переезд в Испанию"
        case "Звонки": return "Заметки сохранены · настоящая телефония ещё не подключена"
        default: return "Личный помощник · время Ташкента, UTC+5"
        }
    }
    func panel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) { Text(title).font(.headline); content() }.padding(22).frame(maxWidth: .infinity, alignment: .leading).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.secondary.opacity(0.1))).shadow(color: .black.opacity(0.035), radius: 12, y: 6)
    }
    var dashboard: some View {
        VStack(alignment: .leading, spacing: 18) {
            ReactorView(a: a, output: a.voice)
            panel("Пульт Барбоса") {
                HStack {
                    Button(a.data.preferences.wakeEnabled == true ? "Выключить отклик на имя" : "Включить «Барбос»") { a.setWakeEnabled(a.data.preferences.wakeEnabled != true) }.buttonStyle(.borderedProminent)
                    Button("Мой iPhone") { a.section = "Мой iPhone" }
                }
                Text("Скажи: «Барбос, напомни через две минуты проверить ДЗ». Я сохраню задачу и напишу на телефон, если он подключён.").foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Label(a.busy ? "Выполняю" : "Готов", systemImage: a.busy ? "hourglass" : "checkmark.circle.fill").foregroundStyle(.green)
                    if a.data.preferences.wakeEnabled == true { Label("Отклик по имени", systemImage: "mic.fill").foregroundStyle(.blue) }
                }.font(.caption.bold())
                Text(a.wakeStatus).font(.caption).foregroundStyle(.secondary)
                Button("Работать") { a.work() }.buttonStyle(.borderedProminent)
                Button("Открыть Telegram") { a.openApplication("telegram") }
                Text("«Барбос, открой ТГ», «запиши заметку…», «разбуди завтра в 8:00» или вопрос по домашке.")
                ViewThatFits { HStack { quickButtons }; VStack(alignment: .leading) { quickButtons } }
                Text(a.data.preferences.provider == "none" ? "Свободный разговор и ДЗ: выбери модель в настройках." : "Провайдер: \(a.data.preferences.provider). \(a.modelStatus)").font(.caption).foregroundStyle(.secondary)
            }
            panel("Ближайшие дела") {
                let items = a.data.items.filter { $0.status == .pending || $0.status == .ringing }.sorted { $0.date < $1.date }
                if items.isEmpty { Text("Пока ничего не запланировано.").foregroundStyle(.secondary) }
                ForEach(Array(items.prefix(5))) { item in Text("\(Dates.label(item.date)) · \(item.title)") }
                Button("Планы на завтра") { Task { await a.plans(tomorrow: true) } }
            }
            panel("Голосовой будильник") {
                DatePicker("Когда разбудить", selection: $alarmDate).environment(\.timeZone, Dates.calendar.timeZone)
                Button("Проверить будильник через 10 секунд") { a.testAlarm() }.disabled(!a.data.preferences.proactive || a.data.preferences.allowAlarms == false)
                Button("Поставить будильник") { a.addLocal(title: "Пора вставать", date: alarmDate, kind: .alarm) }
                Text("Для голоса приложение должно быть запущено, а Mac — бодрствовать. При закрытом приложении доступны системные уведомления, если они разрешены. Это не телефонный звонок.").font(.caption).foregroundStyle(.secondary)
                if !a.data.preferences.proactive { Button("Разрешить инициативные напоминания") { a.data.preferences.proactive = true } }
            }
        }
    }
    @ViewBuilder var quickButtons: some View {
        Button("Поговорить") { a.section = "Голос" }
        Button("Задать вопрос") { a.section = "Чат" }
        Button("Добавить задачу") { a.section = "Задачи" }
    }
    var conversation: some View {
        VStack(alignment: .leading, spacing: 16) {
            if a.section == "Голос" {
                ReactorView(a: a, output: a.voice)
                panel(a.listening ? "Слушаю тебя" : "Барбос на связи") {
                    HStack(alignment: .center, spacing: 5) {
                        ForEach(0..<25, id: \.self) { i in
                            Capsule().fill(a.listening ? Color.blue : Color.secondary.opacity(0.3)).frame(width: 5, height: CGFloat(8 + (a.listening ? a.level * Float(20 + (i * 17) % 70) : 4)))
                        }
                    }.frame(maxWidth: .infinity).frame(height: 100).animation(.easeOut(duration: 0.12), value: a.level)
                    Picker("Язык речи", selection: $a.data.preferences.language) { Text("Русский").tag("ru-RU"); Text("English").tag("en-US") }.pickerStyle(.segmented)
                    Button(a.handsFree ? "Завершить голосовой разговор" : "Начать голосовой разговор") { a.setVoiceSession(!a.handsFree) }
                    Button(a.listening ? "Остановить микрофон" : "Перебить и говорить") { a.toggleListening(conversation: true) }
                    Button("Остановить голосовой ответ") { a.voice.stopSpeaking(at: .immediate) }
                    Text("Полоски реагируют на микрофон. В разговоре пауза около 2,5 секунды отправляет фразу; после ответа Барбос снова слушает. Для перебивания нажми кнопку. Без речи микрофон выключается через 25 секунд.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Toggle("Сохранять историю на этом устройстве", isOn: $a.data.preferences.saveHistory)
            if a.lines.isEmpty { Text("История пока пуста. Без сохранения контекст живёт только до закрытия приложения.").foregroundStyle(.secondary) }
            ForEach(a.lines.suffix(60)) { line in
                VStack(alignment: .leading, spacing: 6) { Text(line.role == "user" ? "Ты" : "Барбос").font(.caption.bold()).foregroundStyle(.secondary); Text(line.text).textSelection(.enabled) }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(line.role == "user" ? Color.blue.opacity(0.1) : Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
            }
            if a.busy { ProgressView("Барбос думает…"); if !a.liveReply.isEmpty { Text(a.liveReply).textSelection(.enabled) } }
            composer(chat: true)
            HStack { Button("Очистить историю", role: .destructive) { clearHistory = true }; Spacer(); Text("⌘↩ — отправить").font(.caption).foregroundStyle(.secondary) }
        }
    }
    func composer(chat: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TextEditor(text: $a.input).font(.body).frame(minHeight: 80, maxHeight: 130).padding(8).overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.2)))
            HStack { Button(a.listening ? "Стоп" : "Говорить") { a.toggleListening(conversation: chat) }; Spacer(); Button(chat ? "Отправить" : "Сохранить") { if chat { a.sendChat() } else { a.execute() } }.keyboardShortcut(.return, modifiers: .command).disabled(a.busy || a.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        }
    }
    var tasks: some View {
        VStack(alignment: .leading, spacing: 16) {
            panel("Добавить задачу") { composer(); DatePicker("Когда напомнить", selection: $a.date).environment(\.timeZone, Dates.calendar.timeZone) }
            Button("Прочитать задачи из Apple") { a.loadAppleTasks() }
            ForEach(a.data.items.filter { $0.kind != .event && $0.kind != .review }.sorted { $0.date < $1.date }) { item in itemRow(item) }
        }
    }
    var calendar: some View {
        VStack(alignment: .leading, spacing: 16) {
            panel("Новое событие") {
                composer(); DatePicker("Начало", selection: $a.date).environment(\.timeZone, Dates.calendar.timeZone)
                Stepper("Длительность: \(a.duration) мин", value: $a.duration, in: 5...240, step: 5)
            }
            ForEach(a.data.items.filter { $0.kind == .event }.sorted { $0.date < $1.date }) { item in itemRow(item) }
            panel("Apple Calendar · ближайшие 7 дней") { Button("Загрузить из Apple") { a.loadAppleCalendar() }; Text(a.calendarSummary).textSelection(.enabled) }
        }
    }
    func itemRow(_ item: PlanItem) -> some View {
        panel(item.title) {
            Text("\(Dates.label(item.date)) · \(statusLabel(item.status))\(item.appleID == nil ? " · в Барбосе" : " · связан с Apple")").foregroundStyle(.secondary)
            ViewThatFits {
                HStack { itemButtons(item) }
                VStack(alignment: .leading, spacing: 10) { itemButtons(item) }
            }
        }
    }
    @ViewBuilder func itemButtons(_ item: PlanItem) -> some View {
        if item.status != .done { Button("Готово") { a.complete(item) } }
        Button("Перенести") { moveDate = item.date; moving = item }
        if item.appleID == nil && (item.kind == .event || item.kind == .task) { Button("Добавить в Apple") { a.addApple(item) }.disabled(a.busy) }
        Button("Удалить", role: .destructive) { deleting = item }
    }
    func statusLabel(_ status: ItemStatus) -> String {
        switch status { case .pending: return "запланировано"; case .ringing: return "пора вставать"; case .delivered: return "напоминание показано"; case .done: return "выполнено"; case .missed: return "пропущено, приложение не работало вовремя" }
    }
    var memory: some View {
        VStack(alignment: .leading, spacing: 16) {
            panel(editingFact == nil ? "Запомнить факт" : "Изменить факт") {
                TextField("Название: цель, имя, предпочтение…", text: $factTitle)
                TextField("Что запомнить", text: $factValue)
                HStack { Button("Сохранить") { a.saveFact(id: editingFact, title: factTitle, value: factValue); factTitle = ""; factValue = ""; editingFact = nil }.disabled(factTitle.isEmpty || factValue.isEmpty)
                    if editingFact != nil { Button("Отмена") { editingFact = nil; factTitle = ""; factValue = "" } }
                }
                Text("Заметки спорта и расписания сохранены отдельно. В память попадает только то, что ты сам добавляешь.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(a.data.facts) { fact in
                panel(fact.title) { Text(fact.value).textSelection(.enabled); HStack { Button("Изменить") { factTitle = fact.title; factValue = fact.value; editingFact = fact.id }; Button("Удалить", role: .destructive) { deletingFact = fact } } }
            }
        }
    }
    var settings: some View {
        VStack(alignment: .leading, spacing: 20) {
            panel("Отклик без нажатий") {
                Toggle("Слушать обращение «Барбос»", isOn: Binding(get: { a.data.preferences.wakeEnabled == true }, set: { a.setWakeEnabled($0) }))
                Text(a.wakeStatus).font(.caption).foregroundStyle(.secondary)
                Text("После включения микрофон остаётся активным. До обращения речь не сохраняется и не передаётся языковой модели. Для ожидания имени используется только локальное распознавание Apple; при его отсутствии режим не включится. Mac должен бодрствовать, приложение — работать.").font(.caption).foregroundStyle(.secondary)
                #if os(macOS)
                Button("Запускать Барбоса при входе в Mac") { a.registerLoginItem() }
                #endif
            }
            VoiceSettingsView(a: a, output: a.voice)
            panel("Голос и характер") {
                Toggle("Отвечать голосом", isOn: $a.data.preferences.speakAnswers)
                Picker("Распознавание", selection: $a.data.preferences.language) { Text("Русский").tag("ru-RU"); Text("English").tag("en-US") }
                TextField("Стиль общения", text: $a.data.preferences.style)
                Text("Используются установленные голоса Apple. Дополнительные голоса можно загрузить в настройках системы.").font(.caption).foregroundStyle(.secondary)
            }
            panel("Инициатива Барбоса") {
                Text("Телефонные звонки управляются отдельно в разделе «Телефон». Эти переключатели относятся к локальным напоминаниям.").font(.caption).foregroundStyle(.secondary)
                Toggle("Разрешить самому писать напоминания и запускать будильник", isOn: $a.data.preferences.proactive)
                Toggle("Утренние голосовые будильники", isOn: Binding(get: { a.data.preferences.allowAlarms != false }, set: { a.data.preferences.allowAlarms = $0 }))
                Toggle("Напоминания о задачах", isOn: Binding(get: { a.data.preferences.allowTaskAlerts != false }, set: { a.data.preferences.allowTaskAlerts = $0 }))
                Toggle("Предупреждения о событиях", isOn: Binding(get: { a.data.preferences.allowEventAlerts != false }, set: { a.data.preferences.allowEventAlerts = $0 }))
                Toggle("Ежедневный вечерний обзор задач", isOn: $a.data.preferences.eveningReview)
                Stepper("Обзор в \(a.data.preferences.reviewHour):00 по Ташкенту", value: $a.data.preferences.reviewHour, in: 0...23)
                Button("Запросить системные уведомления") { a.requestNotifications() }
                Text(a.data.preferences.notifications ? "Системные уведомления запрошены и разрешены при последней проверке." : "Системные уведомления пока выключены.").font(.caption)
                if a.data.preferences.notifications { Button("Отключить системные уведомления") { a.data.preferences.notifications = false } }
                Text("Сам пишет только тебе внутри приложения и в уведомлениях по этим сценариям. Самостоятельная рассылка другим людям не включена. Голос не гарантируется во сне Mac или при закрытом приложении.").font(.caption).foregroundStyle(.secondary)
            }
            panel("Модель для общения и ДЗ") {
                Picker("Подключение", selection: $a.data.preferences.provider) { Text("Не подключено").tag("none"); Text("Claude Code · Mac").tag("claude"); Text("Ollama · локальная модель").tag("ollama"); Text("Jarvis-мост · Claude и MCP").tag("jarvis") }
                if a.data.preferences.provider == "jarvis" { Text("Сначала установи и запусти мост в разделе Jarvis. Его инструменты зависят от твоей конфигурации MCP; текст текущего диалога передаётся мосту.").font(.callout) }
                if a.data.preferences.provider == "claude" { Text("Нужен вход в установленный Claude Code. Запросы расходуют доступный лимит твоего аккаунта. Инструменты и автоматические действия Claude отключены; действия выполняет только Барбос.").font(.callout) }
                if a.data.preferences.provider == "ollama" { TextField("Адрес сервера", text: $a.data.preferences.endpoint); TextField("Имя установленной модели", text: $a.data.preferences.model); Text("На iPhone localhost означает сам iPhone. Для модели на Mac нужен отдельный защищённый HTTPS-доступ; он пока не настроен.").font(.caption) }
                Toggle("Передавать память и последние действия выбранной модели", isOn: $a.data.preferences.shareMemoryWithModel)
                Text("При отправке в модель уходит текущий диалог (до 16 реплик). Факты памяти и последние 8 действий — только с включённым переключателем. Расписание и журнал звонков автоматически не передаются.").font(.caption).foregroundStyle(.secondary)
                Button("Проверить ответ модели") { a.input = "Ответь одним словом: привет"; a.sendChat() }.disabled(a.busy || a.data.preferences.provider == "none")
                Text(a.modelStatus).font(.caption)
            }
            panel("Данные и подключения") {
                Toggle("Сохранять историю разговоров", isOn: $a.data.preferences.saveHistory)
                Button("Удалить историю", role: .destructive) { clearHistory = true }
                #if os(macOS)
                Button("Открыть папку данных") { a.openURL(a.folder) }
                #endif
                Text("Telegram подключается в отдельном разделе. Сотовые звонки открываются через системную телефонию Mac; автоответчик не подключён. Garmin и WHOOP настроим на телефоне. Google Calendar и синхронизация памяти ещё не подключены.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
    var legacy: some View {
        VStack(alignment: .leading, spacing: 16) {
            if a.section == "Звонки" { Text("Здесь ручной журнал. Автоответчик «анчоус / отказано», запись до 2 минут и повтор подсказки каждые 10 секунд сохранены в требованиях, но к телефонной сети не подключены.") }
            if a.section == "Спорт" { Text("Тренировки с резинками нужно согласовать с расписанием футбола. До уточнения пересечений дополнительные нагрузки не назначены.") }
            if a.section == "Открыть" { Text("Введи «Телеграм», HTTPS-адрес или поисковый запрос. Отправка по явной команде требует входа в разделе Telegram.") }
            composer()
            if a.section != "Открыть" { panel("Сохранённые записи") { Text(a.saved).textSelection(.enabled) } }
        }
    }
    func alarmCard(_ id: UUID) -> some View {
        panel("Доброе утро! Пора вставать") {
            HStack { Button("Ещё 5 минут") { a.snooze() }; Button("Я встал") { a.stopAlarm(id); a.say("Хорошего дня, Арс!") } }
            Button("Ответить голосом") { a.toggleListening(conversation: true) }
        }
    }
}
