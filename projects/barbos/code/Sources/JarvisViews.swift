import SwiftUI
import AVFoundation

struct ReactorView: View {
    @ObservedObject var a: Assistant
    @ObservedObject var output: VoiceOutput
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var active: Bool { a.listening || output.isSpeaking || a.busy }
    var color: Color { a.busy ? .orange : output.isSpeaking ? .mint : .cyan }
    var state: String { a.busy ? "Думаю" : output.isSpeaking ? "Говорю" : a.listening ? (a.wakeStandby ? "Жду «Барбос»" : "Слушаю") : "На связи" }
    var body: some View {
        VStack(spacing:12) {
            TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1.0 / 24)) { timeline in
                reactor(time:reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
            }
            HStack { Circle().fill(a.listening ? Color.green : Color.secondary).frame(width:7,height:7); Text(state).font(.callout.weight(.medium)) }.frame(maxWidth:.infinity)
        }
    }
    func reactor(time: Double) -> some View {
        ZStack {
            Circle().fill(color.opacity(0.07)).frame(width:240,height:240).blur(radius:15)
            ForEach(0..<4,id: \.self) { index in ring(index,time:time) }
            Circle().fill(RadialGradient(colors:[color.opacity(0.8),color.opacity(0.08)],center:.center,startRadius:1,endRadius:50)).frame(width:90,height:90).scaleEffect(1 + (a.listening ? Double(a.level) * 0.3 : 0))
            Image(systemName:"pawprint.fill").font(.system(size:33,weight:.light)).foregroundStyle(.white)
            overlayLabels
        }.frame(maxWidth:.infinity).frame(height:290)
            .background(Color.cyan.opacity(0.035),in:RoundedRectangle(cornerRadius:24))
            .overlay(RoundedRectangle(cornerRadius:24).stroke(Color.cyan.opacity(0.2)))
    }
    func ring(_ index: Int, time: Double) -> some View {
        let size = CGFloat(100 + index * 34)
        let rotation = time * (active ? 14.0 : 3.0) * (index % 2 == 0 ? 1.0 : -1.0) + Double(index) * 53
        return Circle().trim(from:0.04,to:0.82)
            .stroke(color.opacity(0.28 + Double(index) * 0.12),style:StrokeStyle(lineWidth:index == 0 ? 3 : 1,dash:index == 2 ? [2,6] : []))
            .frame(width:size,height:size).rotationEffect(.degrees(rotation))
    }
    var overlayLabels: some View {
        VStack {
            HStack {
                Text("Барбос").font(.system(size:15,weight:.medium,design:.rounded)); Spacer()
                Text(a.listening ? "Микрофон включён" : "Микрофон выключен").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            HStack { Text("Арс · Ташкент"); Spacer(); Text("Личный помощник") }.font(.caption).foregroundStyle(.secondary)
        }.padding(20)
    }
}
struct VoiceSettingsView: View {
    @ObservedObject var a: Assistant
    @ObservedObject var output: VoiceOutput
    @State private var key = ""
    @State private var keyStatus = ""
    @State private var voices = AVSpeechSynthesisVoice.speechVoices()
    func voiceList(_ prefix: String) -> [AVSpeechSynthesisVoice] { voices.filter { $0.language.hasPrefix(prefix) }.sorted { $0.name < $1.name } }
    func label(_ v: AVSpeechSynthesisVoice) -> String { v.name + (v.quality.rawValue > 1 ? " · улучшенный" : "") }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Голос Барбоса").font(.headline)
            Picker("Движок", selection: Binding(get: { a.data.preferences.voiceEngine ?? "apple" }, set: { a.data.preferences.voiceEngine = $0 })) {
                Text("Apple · без подписки").tag("apple"); Text("ElevenLabs · свой ключ и лимит").tag("elevenlabs")
            }
            Picker("Русский голос", selection: Binding(get: { a.data.preferences.russianVoiceID ?? "" }, set: { a.data.preferences.russianVoiceID = $0 })) {
                Text("Авто · лучшее установленное качество").tag(""); ForEach(voiceList("ru"), id: \.identifier) { v in Text(label(v)).tag(v.identifier) }
            }
            Picker("English voice", selection: Binding(get: { a.data.preferences.englishVoiceID ?? "" }, set: { a.data.preferences.englishVoiceID = $0 })) {
                Text("Auto · best installed quality").tag(""); ForEach(voiceList("en"), id: \.identifier) { v in Text(label(v)).tag(v.identifier) }
            }
            Text("Темп").font(.caption); Slider(value: Binding(get: { VoiceProfile.rate(a.data.preferences.voiceRate) }, set: { a.data.preferences.voiceRate = $0 }), in: 0.35...0.60)
            Text("Высота голоса").font(.caption); Slider(value: Binding(get: { VoiceProfile.pitch(a.data.preferences.voicePitch) }, set: { a.data.preferences.voicePitch = $0 }), in: 0.75...1.25)
            HStack {
                Button("Естественный") { a.data.preferences.voiceRate = 0.47; a.data.preferences.voicePitch = 1.0 }
                Button("Спокойный") { a.data.preferences.voiceRate = 0.44; a.data.preferences.voicePitch = 0.94 }
                Button("Энергичный") { a.data.preferences.voiceRate = 0.5; a.data.preferences.voicePitch = 1.0 }
                Button("Киношный") { a.data.preferences.voiceRate = 0.45; a.data.preferences.voicePitch = 0.88 }
            }
            if a.data.preferences.voiceEngine == "elevenlabs" {
                TextField("Voice ID из ElevenLabs", text: Binding(get: { a.data.preferences.elevenVoiceID ?? "" }, set: { a.data.preferences.elevenVoiceID = $0 }))
                SecureField("ElevenLabs API key", text: $key)
                HStack {
                    Button("Сохранить ключ в Keychain") { do { try VoiceKey.save(key); key = ""; keyStatus = "Ключ сохранён" } catch { keyStatus = error.localizedDescription } }.disabled(key.isEmpty)
                    Button("Удалить ключ", role: .destructive) { do { try VoiceKey.remove(); keyStatus = "Ключ удалён" } catch { keyStatus = error.localizedDescription } }
                }
                Text(keyStatus).font(.caption)
                Text("При выборе ElevenLabs текст ответа отправляется этому сервису и расходует его лимит. Настройки темпа/высоты выше относятся к Apple. При ошибке сети Барбос вернётся к Apple и покажет причину.").font(.caption).foregroundStyle(.secondary)
            }
            ViewThatFits { HStack { tests }; VStack(alignment: .leading) { tests } }
            Text(output.status).font(.caption).textSelection(.enabled)
            Text("Если русских голосов мало, загрузи улучшенный голос в системных настройках универсального доступа и нажми «Обновить список». Голос не клонируется; аудио из фильма не используется.").font(.caption).foregroundStyle(.secondary)
            Toggle("Перебивать ответ обращением «Барбос»", isOn: Binding(get: { a.data.preferences.interruptByName ?? false }, set: { a.data.preferences.interruptByName = $0 }))
            Text("Нужны разрешённый микрофон и локальное распознавание. Для первой проверки используй наушники. Кнопка остановки остаётся доступной.").font(.caption).foregroundStyle(.secondary)
        }.padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
    }
    @ViewBuilder var tests: some View {
        Button("Прослушать русский") { output.speak("На связи, Арс. Я Барбос. Готов помочь с делами, учёбой и тренировками.", preferences: a.data.preferences) }
        Button("Preview English") { output.speak("Ready when you are, Ars. Let's get to work.", preferences: a.data.preferences) }
        Button("Стоп") { output.stopSpeaking(at: .immediate) }
        Button("Обновить список") { voices = AVSpeechSynthesisVoice.speechVoices() }
    }
}
struct JarvisSettingsView: View {
    @ObservedObject var a: Assistant
    @ObservedObject var connection: JarvisConnection
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Jarvis · подключаемый модуль").font(.title2.bold())
            Text("Идеи adewaskar/jarvis адаптированы к нативному Барбосу. Полный оригинал устанавливается отдельно: прежняя память, задачи, заметки и Telegram сохраняются.")
            TextField("Адрес моста", text: Binding(get: { a.data.preferences.jarvisEndpoint ?? "http://127.0.0.1:8787" }, set: { a.data.preferences.jarvisEndpoint = $0 }))
            Button("Установить исходный Jarvis") { connection.install() }.disabled(connection.busy)
            Button("Проверить мост") { connection.check(a.data.preferences.jarvisEndpoint ?? "http://127.0.0.1:8787") }.disabled(connection.busy)
            Button("Открыть полный интерфейс Jarvis") { a.openURL(URL(string:"http://localhost:5173")!) }
            if connection.busy { ProgressView() }
            Text(connection.status).textSelection(.enabled)
            Text("После установки запусти ~/Barbos/start-jarvis.sh в Терминале. Нужны Node.js 20+ и вход в Claude Code. Затем можно выбрать «Jarvis-мост» в настройках модели. Исходный веб-интерфейс используй в Chrome/Edge, отдельно от нативного микрофона Барбоса.").font(.callout)
            Text("В мосте по умолчанию выключены внешние действия с изменениями. Сообщения Telegram по твоей явной команде отправляет наш проверяемый адаптер. Камера, Android-управление и неподключённые MCP не считаются доступными.").font(.caption).foregroundStyle(.secondary)
            Link("Исходный проект и лицензия", destination: URL(string:"https://github.com/adewaskar/jarvis")!)
        }.padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
    }
}
struct DiagnosticsView: View {
    @ObservedObject var a: Assistant
    @ObservedObject var output: VoiceOutput
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Диагностика").font(.headline)
            LabeledContent("Микрофон", value: a.listening ? "Активен" : "Выключен")
            LabeledContent("Сигнал микрофона", value: String(format: "%.3f", a.level))
            LabeledContent("Оценка шума RMS", value: String(format: "%.4f", a.noiseFloor))
            LabeledContent("Голос", value: output.selectedVoice.isEmpty ? "Ещё не запускался" : output.selectedVoice)
            LabeledContent("Состояние аудио", value: output.phase)
            Text(output.status).font(.caption).textSelection(.enabled)
            Text(a.wakeStatus).font(.caption)
            Text(a.modelStatus).font(.caption)
        }.padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
    }
}
