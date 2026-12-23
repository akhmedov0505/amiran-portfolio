import SwiftUI

struct SetupView: View {
    @ObservedObject var a: Assistant
    @ObservedObject var output: VoiceOutput
    @State private var guide = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Label(BuildInfo.windowTitle, systemImage: "checkmark.seal.fill").font(.title.bold()).foregroundStyle(.blue)
                Text("Арс, начинаем с простого. Сначала проверим Telegram и голос, потом подключим разговоры и расписание.")
                Text("Это версия \(BuildInfo.version). Раздел Telegram есть и в меню слева, и на кнопке ниже.").font(.callout).foregroundStyle(.secondary)
                HStack { Button("Открыть Telegram-настройку") { a.section = "Telegram" }.buttonStyle(.borderedProminent); Button("Полная инструкция") { guide = true } }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading).background(Color.blue.opacity(0.07), in: RoundedRectangle(cornerRadius: 20))
            card("1. Проверь обычные команды") {
                Text("Для открытия приложений, поиска, задач и заметок языковая модель не нужна.")
                ViewThatFits { HStack { checks }; VStack(alignment: .leading) { checks } }
                Text("В чате можно написать «открой сайт youtube.com» или «найди в браузере погоду в Ташкенте».").font(.caption).foregroundStyle(.secondary)
            }
            card("2. Сделай голос обычным") {
                Button("Включить естественную настройку и прослушать") {
                    a.data.preferences.voiceEngine = "apple"; a.data.preferences.voiceRate = 0.47; a.data.preferences.voicePitch = 1.0; a.persist()
                    output.speak("Арс, я здесь. Давай спокойно разберёмся с делами. Что нужно сделать первым?", preferences: a.data.preferences)
                }
                Text("Обычный тембр, без искусственного понижения. Тембр зависит от установленных голосов Apple. Если доступна только Милена, новый тембр нужно сначала загрузить в настройках macOS.").font(.caption).foregroundStyle(.secondary)
                Button("Выбрать голос и характер") { a.section = "Настройки" }
                Text(output.status).font(.caption).textSelection(.enabled)
            }
            card("3. Включи отклик по имени") {
                Toggle("Слушать обращение «Барбос»", isOn: Binding(get: { a.data.preferences.wakeEnabled == true }, set: { a.setWakeEnabled($0) }))
                Text(a.wakeStatus).font(.caption).foregroundStyle(.secondary)
                Text("Разреши микрофон и речь. Когда появится «Жду “Барбос”», скажи «Барбос, открой ТГ». Для ожидания имени нужна поддержка локального распознавания. Если она недоступна, используй «Голос» → «Начать голосовой разговор».").font(.caption)
            }
            card("4. Подключи Telegram") {
                Text("Telegram → Установить модуль → свои API ID и hash → номер → код входа → Проверить подключение. Всё вводится только в приложении.")
                Button("Перейти к подключению") { a.section = "Telegram" }
                Text("Первая голосовая проверка после входа: «Барбос, напиши себе в ТГ привет». Затем помолчи примерно четыре секунды.").font(.caption)
            }
            card("5. Выбери браузер") {
                Picker("Открывать сайты в", selection: Binding(get: { a.data.preferences.browser ?? "system" }, set: { a.data.preferences.browser = $0; a.persist() })) { Text("Браузер системы").tag("system"); Text("Safari").tag("safari"); Text("Chrome").tag("chrome") }
                Text("Барбос открывает сайты и поисковую выдачу. Самостоятельное чтение страниц требует подключённого Jarvis/MCP; сейчас оно не включено автоматически.").font(.caption).foregroundStyle(.secondary)
            }
            card("6. Проверь напоминания и будильник") {
                Text("В настройках разреши инициативные напоминания и утренние будильники. Затем на Главной нажми «Проверить будильник через 10 секунд». После приветствия скажи «дай ещё пять минут».").font(.callout)
                Button("Открыть Главную") { a.section = "Главная" }
            }
            card("7. Бесплатная связь с iPhone") {
                Text("Барбос пишет в Telegram на телефон и принимает команды. Без Twilio, платного сервера и установки приложения на iPhone.")
                Button("Подключить мой iPhone") { a.section = "Мой iPhone" }
            }
            card("Где запущена эта версия") {
                Text(BuildInfo.runningPath).font(.caption.monospaced()).textSelection(.enabled)
                Text("Если снова увидишь «Первая локальная версия» без номера 0.8 — открылась старая копия. Запусти установщик из скачанного пакета ещё раз.").font(.caption).foregroundStyle(.secondary)
            }
        }.sheet(isPresented: $guide) {
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text("Барбос: инструкция").font(.title2); Spacer(); Button("Закрыть") { guide = false } }
                ScrollView { Text(guideText).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            }.padding(24).frame(minWidth: 360, minHeight: 500)
        }
    }
    @ViewBuilder var checks: some View {
        Button("Открыть Telegram") { a.openApplication("telegram") }
        Button("Проверить поиск") { a.searchInBrowser("погода в Ташкенте") }
        Button("Открыть чат") { a.section = "Чат" }
    }
    func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { Text(title).font(.headline); content() }.padding(22).frame(maxWidth: .infinity, alignment: .leading).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
    var guideText: String {
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("PHONE-LINK-RU.md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return "Инструкция находится в ~/Barbos/START-HERE-RU.md." }; return text
    }
}
