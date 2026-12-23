import SwiftUI

struct PhoneView: View {
    @ObservedObject var a: Assistant
    @ObservedObject var connection: PhoneConnection
    @State private var when = Date().addingTimeInterval(300)
    @State private var help = false
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            Label("Звонки на твой телефон",systemImage:"phone.arrow.up.right").font(.title2.bold())
            Text("Барбос может позвонить на один твой настроенный номер через Twilio. Нужны аккаунт сервиса, исходящий номер и баланс. Это отдельная платная связь.").foregroundStyle(.secondary)
            Button("Полная настройка звонков — по шагам") { help = true }
            #if os(macOS)
            HStack { Button("1. Создать конфигурацию") { connection.localScript("setup-phone.command") }; Button("2. Запустить сервис на Mac") { connection.localScript("start-phone.command") } }
            #endif
            TextField("Адрес сервиса: http://127.0.0.1:8791 или HTTPS",text:$connection.endpoint)
            SecureField("BARBOS_PHONE_API_TOKEN",text:$connection.tokenDraft)
            HStack { Button("Сохранить подключение") { connection.save() }.disabled(connection.busy); Button("Проверить сервис и статусы") { connection.check() }.disabled(connection.busy) }
            if let state = connection.health {
                Text("Свой номер: \(state.own_number) · лимит \(state.daily_limit) попыток/день · речь \(state.speech ? "включена" : "кнопки 1/2")").font(.caption)
                Text(state.configured ? "Формат настроек сервера заполнен. Аккаунт и доставка проверяются настоящим тестом." : "На сервере не хватает параметров Twilio/HTTPS/номеров.").font(.caption)
            }
            Toggle("Разрешить платные звонки мне",isOn:Binding(get:{a.data.preferences.phoneCallsAllowed == true},set:{a.phonePermission($0)})).disabled(connection.busy)
            Text("Выключение отменяет будущие задания на доступном сервисе. Если сервис недоступен, результат отмены будет указан в статусе. Уже начатый звонок можно завершить на телефоне.").font(.caption).foregroundStyle(.secondary)
            Button("Сделать платный проверочный звонок мне") { a.schedulePhoneWake(Date().addingTimeInterval(2),test:true) }.disabled(connection.busy || a.data.preferences.phoneCallsAllowed != true)
            DatePicker("Разбудить звонком",selection:$when).environment(\.timeZone,Dates.calendar.timeZone)
            Button("Назначить звонок") { a.schedulePhoneWake(when) }.disabled(connection.busy || a.data.preferences.phoneCallsAllowed != true)
            Text("Голосом: «Барбос, разбуди звонком завтра в 8:00». Или: «Барбос, позвони мне на телефон». В звонке: 1 — ещё 5 минут, 2 — уже встал; при включённой речи доступны те же ответы голосом.").font(.callout)
            if connection.busy { ProgressView() }
            Text(connection.status).textSelection(.enabled).padding().frame(maxWidth:.infinity,alignment:.leading).background(Color.blue.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
            Text("Локальный сервис звонит только пока Mac и туннель работают. Для звонков с выключенным Mac нужен постоянно работающий сервер с HTTPS и постоянным диском.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Text("Звонки на сервисе").font(.headline)
            ForEach(connection.jobs) { job in
                VStack(alignment:.leading,spacing:7) {
                    Text("\(Dates.label(job.date)) · \(job.title)").font(.headline)
                    Text("Статус: \(job.stateLabel) · ответ: \(job.decisionLabel)").font(.caption)
                    if let sid = job.sid { Text("Call SID: " + sid).font(.caption.monospaced()).textSelection(.enabled) }
                    if !job.detail.isEmpty { Text(job.detail).font(.caption).foregroundStyle(.orange) }
                    if job.state == "scheduled" { Button("Отменить будущий звонок",role:.destructive) { connection.cancel(job.id) }.disabled(connection.busy) }
                }.padding().frame(maxWidth:.infinity,alignment:.leading).background(.regularMaterial,in:RoundedRectangle(cornerRadius:12))
            }
        }.sheet(isPresented:$help) {
            VStack(alignment:.leading,spacing:12) { HStack { Text("Телефон: полная настройка").font(.title2); Spacer(); Button("Закрыть") { help = false } }; ScrollView { Text(instructions).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) } }.padding(24).frame(minWidth:360,minHeight:500)
        }
    }
    var instructions: String {
        guard let path = Bundle.main.resourceURL?.appendingPathComponent("PHONE-SETUP-RU.md"), let text = try? String(contentsOf:path,encoding:.utf8) else { return "Инструкция находится в ~/Barbos/PHONE-SETUP-RU.md." }; return text
    }
}
