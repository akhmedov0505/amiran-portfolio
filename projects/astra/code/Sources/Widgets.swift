import SwiftUI
import AppKit

enum WidgetKind: String, CaseIterable, Identifiable {
    case clock, weather, music, notes, tasks, reminders, system, currency, calendar
    var id: String { rawValue }
    var title: String { ["clock": "Часы", "weather": "Погода", "music": "Музыка", "notes": "Заметки", "tasks": "Задачи", "reminders": "Напоминания", "system": "Система", "currency": "Курс валют", "calendar": "Календарь"][rawValue]! }
    var size: CGSize { switch self { case .clock, .currency: return .init(width: 220, height: 130); case .weather, .music, .system: return .init(width: 290, height: 150); default: return .init(width: 290, height: 270) } }
}
extension AppModel {
    func widget(_ id: String) -> WidgetState { s.widgets.first { $0.id == id } ?? WidgetState(id: id) }
    func setWidget(_ id: String, _ f: (inout WidgetState) -> Void) {
        var w = widget(id); f(&w)
        if let i = s.widgets.firstIndex(where: { $0.id == id }) { if s.widgets[i] != w { s.widgets[i] = w } } else { s.widgets.append(w) }
    }
}

struct WidgetBody: View {
    @ObservedObject var m: AppModel
    var kind: WidgetKind
    let ru = Locale(identifier: "ru_RU")
    func head(_ i: String, _ t: String, _ n: String = "") -> some View { HStack { Image(systemName: i).font(.system(size: 13)).frame(width: 30, height: 30).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 9)); Text(t).font(.system(size: 14, weight: .semibold)); Spacer(); Text(n).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.6)) } }
    func line<V: View>(@ViewBuilder _ v: () -> V) -> some View { HStack(spacing: 9) { v() }.font(.system(size: 12.5)).padding(.horizontal, 11).padding(.vertical, 8).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 11)) }
    func x(_ a: @escaping () -> Void) -> some View { Button(action: a) { Image(systemName: "xmark").font(.system(size: 9)).foregroundStyle(.white.opacity(0.5)) }.buttonStyle(.plain).accessibilityLabel("Удалить") }
    func empty(_ t: String) -> some View { Text(t).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45)).frame(maxWidth: .infinity, alignment: .leading) }
    func gauge(_ n: String, _ v: Double) -> some View { HStack { Text(n).frame(width: 82, alignment: .leading); GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.1)); Capsule().fill(v > 0.85 ? bad : .white.opacity(0.8)).frame(width: g.size.width * v) } }.frame(height: 7); Text("\(Int(v * 100))%").monospacedDigit().frame(width: 38, alignment: .trailing) }.font(.system(size: 12.5)) }
    func ctl(_ i: String, _ c: String, big: Bool = false, _ label: String) -> some View { Button { m.music(c) } label: { Image(systemName: i).font(.system(size: big ? 16 : 13)).foregroundStyle(big ? .black : .white).frame(width: big ? 38 : 31, height: big ? 38 : 31).background(.white.opacity(big ? 1 : 0.14), in: Circle()) }.buttonStyle(.plain).accessibilityLabel(label) }
    var icon: String { let w = m.weather; return w.contains("дождь") || w.contains("ливень") || w.contains("морось") ? "cloud.rain" : w.contains("снег") ? "cloud.snow" : w.contains("гроза") ? "cloud.bolt" : w.contains("ясно") ? "sun.max" : w.contains("туман") ? "cloud.fog" : "cloud.sun" }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content; Spacer(minLength: 0) }.padding(15).frame(width: kind.size.width, height: kind.size.height, alignment: .topLeading)
            .background(LinearGradient(colors: [Color(red: 0.24, green: 0.245, blue: 0.28), Color(red: 0.11, green: 0.11, blue: 0.135)], startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.95), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.18))).foregroundStyle(.white).preferredColorScheme(.dark)
    }
    @ViewBuilder var content: some View {
        switch kind {
        case .clock: TimelineView(.periodic(from: .now, by: 1)) { t in VStack(alignment: .leading, spacing: 4) { Text(t.date, format: .dateTime.locale(ru).hour().minute()).font(.system(size: 48, weight: .bold)).monospacedDigit(); Text(t.date.formatted(.dateTime.locale(ru).weekday(.wide).day().month(.wide))).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)) } }
        case .weather:
            let deg = groups("(-?\\d+)°", m.weather)?[1]
            HStack { Label(m.weather.split(separator: ":").first.map(String.init).flatMap { deg == nil ? nil : $0 } ?? m.s.city, systemImage: "mappin.and.ellipse").font(.system(size: 12.5)); Spacer(); Button { m.refreshWeather() } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain).accessibilityLabel("Обновить погоду") }
            HStack(spacing: 12) { Image(systemName: icon).font(.system(size: 34, weight: .light)); Text(deg.map { "\($0)°" } ?? "…").font(.system(size: 42, weight: .bold)) }
            Text(groups("°, (.+)$", m.weather)?[1] ?? m.weather).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(2)
        case .music:
            HStack(spacing: 11) { RoundedRectangle(cornerRadius: 14).fill(RadialGradient(colors: [.white.opacity(0.45), .white.opacity(0.07)], center: .topLeading, startRadius: 0, endRadius: 130)).frame(width: 88, height: 88).overlay(Image(systemName: "music.note").font(.system(size: 28)))
                VStack(alignment: .leading, spacing: 12) { Text(m.track.isEmpty ? "Музыка" : m.track).font(.system(size: 13.5, weight: .semibold)).lineLimit(2); HStack(spacing: 5) { ctl("backward.end.fill", "previous", "Назад"); ctl("play.fill", "play", big: true, "Играть"); ctl("pause.fill", "pause", "Пауза"); ctl("forward.end.fill", "next", "Дальше") } } }.frame(maxHeight: .infinity)
        case .notes:
            head("note.text", "Заметки", "\(m.s.notes.count)")
            ScrollView { VStack(spacing: 6) { if m.s.notes.isEmpty { empty("Пока пусто") }; ForEach(m.s.notes) { n in line { Text(n.text).frame(maxWidth: .infinity, alignment: .leading); x { m.s.notes.removeAll { $0.id == n.id } } } } } }
            TextField("+ Новая заметка", text: $m.noteDraft).fieldBox().onSubmit { let t = m.noteDraft.trimmingCharacters(in: .whitespaces); if !t.isEmpty { m.s.notes.insert(Note(text: t), at: 0); m.noteDraft = "" } }
        case .tasks:
            head("checklist", "Задачи", "\(m.s.tasks.filter(\.done).count)/\(m.s.tasks.count)")
            ScrollView { VStack(spacing: 6) { if m.s.tasks.isEmpty { empty("Что сделаем сегодня?") }; ForEach(m.s.tasks) { t in line { Button { if let i = m.s.tasks.firstIndex(where: { $0.id == t.id }) { m.s.tasks[i].done.toggle() } } label: { Image(systemName: t.done ? "checkmark.square.fill" : "square") }.buttonStyle(.plain).accessibilityLabel("Готово"); Text(t.text).strikethrough(t.done).opacity(t.done ? 0.5 : 1).frame(maxWidth: .infinity, alignment: .leading); x { m.s.tasks.removeAll { $0.id == t.id } } } } } }
            TextField("+ Новая задача", text: $m.taskDraft).fieldBox().onSubmit { let t = m.taskDraft.trimmingCharacters(in: .whitespaces); if !t.isEmpty { m.s.tasks.append(TaskItem(text: t)); m.taskDraft = "" } }
        case .reminders:
            head("bell", "Напоминания", "\(m.s.reminders.count)")
            ScrollView { VStack(spacing: 6) { if m.s.reminders.isEmpty { empty("Скажи: «напомни в 19:00 позвонить маме»") }; ForEach(m.s.reminders) { r in line { Text(r.date, format: .dateTime.locale(ru).hour().minute()).font(.system(size: 13, weight: .bold)).monospacedDigit(); VStack(alignment: .leading) { Text(r.text); Text(r.daily == true ? "Каждый день" : r.date.formatted(.dateTime.locale(ru).day().month(.wide))).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)) }.frame(maxWidth: .infinity, alignment: .leading)
                Button { if let i = m.s.reminders.firstIndex(where: { $0.id == r.id }) { m.s.reminders[i].daily = r.daily == true ? nil : true } } label: { Image(systemName: "repeat").foregroundStyle(r.daily == true ? gold : .white.opacity(0.4)) }.buttonStyle(.plain).help("Каждый день").accessibilityLabel("Каждый день"); x { m.s.reminders.removeAll { $0.id == r.id } } } } } }
        case .system: head("cpu", "Система"); gauge("Процессор", m.cpu); gauge("Память", m.ram); Text("Свободно на диске: \(Mac.freeDisk())").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55))
        case .currency:
            HStack { Text("USD / \(m.s.currency.uppercased())").font(.system(size: 13, weight: .semibold)); Spacer(); Button { m.refreshRates() } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain).accessibilityLabel("Обновить курс") }
            Spacer(minLength: 0); Text(m.rates.isEmpty ? "…" : m.rates).font(.system(size: 32, weight: .bold)).lineLimit(1).minimumScaleFactor(0.5)
        case .calendar:
            let cal = { var c = Calendar(identifier: .gregorian); c.locale = ru; c.firstWeekday = 2; return c }(), now = Date(), first = cal.date(from: cal.dateComponents([.year, .month], from: now))!
            let skip = (cal.component(.weekday, from: first) + 5) % 7, days = cal.range(of: .day, in: .month, for: now)!.count, today = cal.component(.day, from: now)
            head("calendar", now.formatted(.dateTime.locale(ru).month(.wide).year()).capitalized)
            LazyVGrid(columns: Array(repeating: .init(spacing: 2), count: 7), spacing: 3) {
                ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"], id: \.self) { Text($0).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)) }
                ForEach(0..<(skip + days), id: \.self) { i in let d = i - skip + 1; Text(d > 0 ? "\(d)" : "").font(.system(size: 12, weight: d == today ? .bold : .regular)).foregroundStyle(d == today ? .black : .white).frame(width: 25, height: 25).background(d == today ? Color.white : .clear, in: Circle()) } }
        }
    }
}

final class WidgetPanel: NSPanel { override var canBecomeKey: Bool { true } }
final class WidgetHost: NSHostingView<AnyView> { override var mouseDownCanMoveWindow: Bool { true }; override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true } }

/// Держит на рабочем столе ровно те виджеты, которые включены.
final class WidgetDesk {
    let m: AppModel; var panels: [String: WidgetPanel] = [:]; var watch: Any?, timer: Timer?
    init(_ m: AppModel) {
        self.m = m
        watch = m.$s.map(\.widgets).removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] in self?.sync($0) }
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in self?.data() }
    }
    func data() { if panels["weather"] != nil { m.refreshWeather() }; if panels["currency"] != nil { m.refreshRates() } }
    func sync(_ ws: [WidgetState]) {
        for (i, k) in WidgetKind.allCases.enumerated() {
            let w = ws.first { $0.id == k.id } ?? WidgetState(id: k.id)
            guard w.on else { panels.removeValue(forKey: k.id)?.close(); continue }
            let sz = CGSize(width: k.size.width * w.scale, height: k.size.height * w.scale), fresh = panels[k.id] == nil
            let p = panels[k.id] ?? make(k)
            p.level = w.pinned ? .floating : NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            if fresh || p.frame.size != sz {
                p.contentView = WidgetHost(rootView: AnyView(WidgetBody(m: m, kind: k).scaleEffect(w.scale).frame(width: sz.width, height: sz.height)))
                let v = NSScreen.main?.visibleFrame ?? .init(x: 0, y: 0, width: 1200, height: 800)
                var o = fresh ? CGPoint(x: w.x, y: w.y) : p.frame.origin
                if (w.x == -1 && w.y == -1 && fresh) || !NSScreen.screens.contains(where: { $0.frame.intersects(.init(origin: o, size: sz)) }) {
                    let busy = panels.filter { $0.key != k.id }.map { $0.value.frame.insetBy(dx: -10, dy: -10) }
                    var spots: [CGPoint] = []; for x in stride(from: v.minX + 24, to: v.maxX - sz.width, by: 20) { for y in stride(from: v.maxY - 20 - sz.height, to: v.minY, by: -20) { spots.append(.init(x: x, y: y)) } }
                    o = spots.first { q in !busy.contains { $0.intersects(.init(origin: q, size: sz)) } } ?? .init(x: v.minX + 24 + Double(i) * 30, y: v.maxY - 20 - sz.height - Double(i) * 30)
                }
                p.setFrame(.init(origin: o, size: sz), display: true)
            }
            if fresh { panels[k.id] = p; p.orderFrontRegardless(); if k == .weather { m.refreshWeather() }; if k == .currency { m.refreshRates() } }
        }
    }
    func make(_ k: WidgetKind) -> WidgetPanel {
        let p = WidgetPanel(contentRect: .init(origin: .zero, size: k.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = "Виджет: " + k.title; p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false; p.isMovableByWindowBackground = true; p.collectionBehavior = [.canJoinAllSpaces, .stationary]
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: p, queue: .main) { [weak self, weak p] _ in guard let self, let p, self.panels[k.id] === p else { return }; self.m.setWidget(k.id) { $0.x = p.frame.minX; $0.y = p.frame.minY } }
        return p
    }
}
