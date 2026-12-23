import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

let good = Color(red: 0.62, green: 0.85, blue: 0.55), bad = Color(red: 0.95, green: 0.5, blue: 0.45), gold = Color(red: 0.93, green: 0.78, blue: 0.45)
extension View {
    func glass(_ r: Double = 20, _ o: Double = 0.075) -> some View {
        background(LinearGradient(colors: [.white.opacity(o * 1.5), .white.opacity(o * 0.7)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: r, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom)))
    }
    func card() -> some View { padding(16).frame(maxWidth: .infinity, alignment: .leading).glass() }
    func pill(_ on: Bool = false) -> some View { padding(.horizontal, 12).padding(.vertical, 7).background(.white.opacity(on ? 0.2 : 0.07), in: Capsule()).contentShape(Capsule()) }
    func fieldBox() -> some View { textFieldStyle(.plain).padding(.horizontal, 12).padding(.vertical, 9).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 11)) }
}
struct Backdrop: View {
    var body: some View {
        ZStack {
            Color(red: 0.035, green: 0.035, blue: 0.045)
            RadialGradient(colors: [Color(red: 0.34, green: 0.35, blue: 0.4), .clear], center: .init(x: 0.28, y: 0.05), startRadius: 0, endRadius: 420)
            RadialGradient(colors: [Color(red: 0.2, green: 0.21, blue: 0.26), .clear], center: .init(x: 0.95, y: 0.75), startRadius: 0, endRadius: 460)
            GeometryReader { g in ForEach(Array([("star", 0.05, 0.2, -14.0), ("cup.and.saucer", 0.95, 0.24, 10), ("moon", 0.93, 0.52, -18), ("sparkles", 0.04, 0.6, 8), ("snowflake", 0.06, 0.88, 12), ("music.note", 0.95, 0.88, 10)].enumerated()), id: \.offset) { _, d in
                Image(systemName: d.0).font(.system(size: 34, weight: .ultraLight)).foregroundStyle(.white.opacity(0.1)).rotationEffect(.degrees(d.3)).position(x: g.size.width * d.1, y: g.size.height * d.2) } }
        }
    }
}

struct CompanionView: View {
    @ObservedObject var m: AppModel
    var look: () -> CGPoint
    var body: some View {
        VStack(spacing: 4) {
            Spacer(minLength: 0)
            if !m.bubble.isEmpty {
                Text(m.bubble).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(.white).lineLimit(6).multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 9).background(Color(red: 0.12, green: 0.12, blue: 0.15).opacity(0.94), in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.2))).shadow(color: .black.opacity(0.3), radius: 6, y: 2).frame(maxWidth: 300).padding(.horizontal, 8)
                    .transition(.scale(scale: 0.8, anchor: .bottom).combined(with: .opacity))
            }
            if m.persona.is3D { Avatar3D(model: m.s.persona, version: m.modelVersion, mood: m.mood, act: m.act, dir: m.dir, outfit: m.outfit, geom: { m.geom = $0 }, look: look, failed: m.modelFailed).frame(width: min(460, 440 * m.s.size * m.shrink), height: min(440, 370 * m.s.size * m.shrink)) }
            else { FigureView(persona: m.s.persona, mood: m.mood, look: look, fps: m.mood == .sleeping ? 10 : 30).frame(width: 200 * m.s.size, height: 260 * m.s.size) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).animation(.spring(duration: 0.3), value: m.bubble.isEmpty)
    }
}

struct MainView: View {
    @ObservedObject var m: AppModel
    var onPet: () -> Void = {}
    let tabs = [("Главная", "house"), ("Рабочий стол", "rectangle.3.group"), ("Команды", "point.topleft.down.to.point.bottomright.curvepath"), ("Мастерская", "storefront"), ("Настройки", "gearshape")]
    func foot(_ t: String, _ i: String, _ on: Bool, _ a: @escaping () -> Void) -> some View { Button(action: a) { Label(t, systemImage: i).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(on ? 1 : 0.5)).pill(on) }.buttonStyle(.plain) }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(0..<tabs.count, id: \.self) { i in
                    Button { m.tab = i } label: { Label(tabs[i].0, systemImage: tabs[i].1).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(m.tab == i ? 1 : 0.65)).padding(.horizontal, 13).padding(.vertical, 8).background(.white.opacity(m.tab == i ? 0.16 : 0), in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain)
                }
            }.padding(4).glass(22, 0.05).padding(.top, 36).padding(.bottom, 12)
            Group { switch m.tab { case 0: ChatView(m: m); case 1: DesktopView(m: m); case 2: EditorView(m: m); case 3: WorkshopView(m: m); default: SettingsView(m: m) } }.frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 6) {
                Text(m.s.userName.isEmpty ? m.s.name : m.s.userName).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5)).frame(width: 120, alignment: .leading)
                Spacer()
                foot("Микрофон", "mic", m.mood == .listening) { m.mic() }
                foot("Голос", m.s.speak ? "speaker.wave.2" : "speaker.slash", m.s.speak) { m.s.speak.toggle(); if !m.s.speak { m.speaker.stop() } }
                foot("Персонаж", "face.smiling", m.petVisible, onPet)
                Spacer(); Color.clear.frame(width: 120, height: 1)
            }.padding(.horizontal, 20).padding(.vertical, 10)
        }
        .frame(minWidth: 900, minHeight: 620).foregroundStyle(.white).tint(.white).background(Backdrop()).ignoresSafeArea().preferredColorScheme(.dark)
    }
}

// MARK: Главная
struct ChatView: View {
    @ObservedObject var m: AppModel
    @FocusState var focus: Bool
    func row(_ t: String, mine: Bool) -> some View {
        HStack { if mine { Spacer(minLength: 120) }
            VStack(alignment: .leading, spacing: 10) { ForEach(Soul.parts(t)) { p in if p.code { CodeBox(part: p) } else { Text(p.text).font(.system(size: 14)).textSelection(.enabled) } } }.padding(.horizontal, 15).padding(.vertical, 10).glass(17, mine ? 0.13 : 0.06)
            if !mine { Spacer(minLength: 120) } }
    }
    var body: some View {
        VStack(spacing: 12) {
            ScrollViewReader { sv in
                ScrollView { VStack(spacing: 10) {
                    if m.s.messages.isEmpty { VStack(spacing: 10) { PersonaView(id: m.s.persona).frame(width: 170, height: 221); Text("Я — \(m.s.name).").font(.system(size: 30, weight: .bold)); Text("Давай работать, играть и общаться!").foregroundStyle(.white.opacity(0.6)) }.padding(.top, 16) }
                    ForEach(m.s.messages) { row($0.text, mine: $0.mine) }
                    if let t = m.streaming { row(t.isEmpty ? "Думаю…" : t, mine: false) }
                    ForEach(m.files, id: \.self) { u in Button { NSWorkspace.shared.activateFileViewerSelecting([u]) } label: { Label(u.lastPathComponent, systemImage: "doc.fill").lineLimit(1).card() }.buttonStyle(.plain) }
                    Color.clear.frame(height: 1).id("end")
                }.frame(maxWidth: 760).frame(maxWidth: .infinity).padding(.horizontal, 24) }
                .onChange(of: m.s.messages.count) { sv.scrollTo("end", anchor: .bottom) }.onChange(of: m.streaming) { sv.scrollTo("end", anchor: .bottom) }.onChange(of: m.files) { sv.scrollTo("end", anchor: .bottom) }
                .onAppear { sv.scrollTo("end", anchor: .bottom); focus = true }
            }
            HStack(spacing: 4) { ForEach(Mode.allCases) { x in Button { m.s.mode = x.rawValue } label: { Label(x.title, systemImage: x.icon).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(m.mode == x ? .black : .white.opacity(0.7)).padding(.horizontal, 14).padding(.vertical, 7).background(.white.opacity(m.mode == x ? 1 : 0), in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain) } }.padding(4).glass(20, 0.05)
            HStack(spacing: 7) { ForEach(m.mode.ideas, id: \.self) { q in Button { m.send(q) } label: { Text(q).font(.system(size: 12)).pill() }.buttonStyle(.plain) } }
            HStack(spacing: 12) {
                TextField(m.mode.hint, text: $m.draft).textFieldStyle(.plain).font(.system(size: 14)).focused($focus).onSubmit(go)
                Button { m.mic() } label: { Image(systemName: m.mood == .listening ? "stop.circle.fill" : "mic").font(.system(size: 16)) }.buttonStyle(.plain).accessibilityLabel("Говорить")
                Button { m.busy ? m.cancel() : go() } label: { Image(systemName: m.busy ? "stop.fill" : "arrow.up").font(.system(size: 13, weight: .bold)).foregroundStyle(.black).frame(width: 30, height: 30).background(.white, in: Circle()) }.buttonStyle(.plain).accessibilityLabel(m.busy ? "Остановить" : "Отправить")
            }.padding(.leading, 18).padding(.trailing, 9).padding(.vertical, 9).glass(24, 0.08).frame(maxWidth: 760).padding(.horizontal, 24)
        }
    }
    func go() { guard !m.busy else { return }; let t = m.draft; m.draft = ""; m.send(t) }
}

// MARK: Рабочий стол
struct DesktopView: View {
    @ObservedObject var m: AppModel
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 14) {
            Text("Виджеты").font(.system(size: 24, weight: .bold))
            Text("Включи нужные, и они появятся на рабочем столе. Там их можно двигать мышкой, а булавка держит виджет поверх окон.").foregroundStyle(.white.opacity(0.55))
            LazyVGrid(columns: [.init(.adaptive(minimum: 290), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                ForEach(WidgetKind.allCases) { k in
                    let w = m.widget(k.rawValue)
                    VStack(spacing: 10) {
                        HStack { Text(k.title).font(.system(size: 13, weight: .semibold)); Spacer()
                            if w.on {
                                Button { m.setWidget(k.rawValue) { $0.pinned.toggle() } } label: { Image(systemName: w.pinned ? "pin.fill" : "pin").foregroundStyle(w.pinned ? gold : .white.opacity(0.6)) }.buttonStyle(.plain).help("Поверх окон").accessibilityLabel("Поверх окон")
                                Button { m.setWidget(k.rawValue) { $0.scale = $0.scale >= 1.4 ? 0.8 : $0.scale + 0.2 } } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.buttonStyle(.plain).help("Размер").accessibilityLabel("Размер") }
                            Toggle("", isOn: Binding(get: { w.on }, set: { v in m.setWidget(k.rawValue) { $0.on = v } })).toggleStyle(.switch).labelsHidden().controlSize(.small).tint(.gray) }
                        WidgetBody(m: m, kind: k)
                    }
                }
            }
        }.padding(24) }.onAppear { if m.weather.isEmpty { m.refreshWeather() }; if m.rates.isEmpty { m.refreshRates() } }
    }
}

// MARK: Редактор команд
struct EditorView: View {
    @ObservedObject var m: AppModel
    let size = CGSize(width: 172, height: 62)
    var body: some View {
        HStack(spacing: 16) { list.frame(width: 250); editor }.padding(.horizontal, 20)
            .onAppear { if m.flowIndex == nil { m.flowID = m.s.flows.first?.id } }
    }
    var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) { Text("Команды").font(.system(size: 14, weight: .semibold)); Spacer()
                Button(action: load) { Image(systemName: "square.and.arrow.down") }.buttonStyle(.plain).help("Загрузить из файла").accessibilityLabel("Загрузить")
                Button(action: store) { Image(systemName: "square.and.arrow.up") }.buttonStyle(.plain).help("Сохранить в файл").accessibilityLabel("Сохранить")
                Button { m.addFlow(.chain("Новая команда", group: "Без группы", [Node(kind: .phrase, value: "моя команда"), Node(kind: .say, value: "Готово!")])) } label: { Image(systemName: "plus").frame(width: 28, height: 28).background(.white.opacity(0.13), in: Circle()) }.buttonStyle(.plain).accessibilityLabel("Новая команда") }
            HStack { Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.4)); TextField("Поиск…", text: $m.search).textFieldStyle(.plain) }.padding(9).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
            ScrollView { VStack(alignment: .leading, spacing: 6) {
                let shown = m.s.flows.filter { m.search.isEmpty || $0.name.localizedCaseInsensitiveContains(m.search) }
                ForEach(Array(Set(shown.map(\.group))).sorted { ($0 == "Без группы" ? 1 : 0, $0) < ($1 == "Без группы" ? 1 : 0, $1) }, id: \.self) { g in
                    let fs = shown.filter { $0.group == g }
                    HStack { Text(g).font(.system(size: 12.5, weight: .semibold)); Spacer(); Text("\(fs.count)").font(.caption).padding(5).background(.white.opacity(0.1), in: Circle()) }.foregroundStyle(.white.opacity(0.75)).padding(.top, 8)
                    ForEach(fs) { f in
                        HStack { VStack(alignment: .leading, spacing: 3) { Text(f.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1); Text(f.summary).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)) }.opacity(f.on ? 1 : 0.5); Spacer()
                            Toggle("", isOn: Binding(get: { f.on }, set: { v in if let i = m.s.flows.firstIndex(where: { $0.id == f.id }) { m.s.flows[i].on = v } })).toggleStyle(.switch).labelsHidden().controlSize(.mini).tint(.gray) }
                            .padding(11).background(.white.opacity(m.flowID == f.id ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 14)).contentShape(Rectangle())
                            .onTapGesture { m.flowID = f.id; m.nodeID = nil; m.pan = .zero; m.zoom = 1 }
                    }
                }
            } }
        }.padding(14).frame(maxHeight: .infinity, alignment: .top).glass()
    }
    func tool(_ t: String, _ i: String, _ a: @escaping () -> Void) -> some View { Button(action: a) { Label(t, systemImage: i).font(.system(size: 12)).padding(.horizontal, 10).padding(.vertical, 7).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 9)) }.buttonStyle(.plain) }
    @ViewBuilder var editor: some View {
        if let i = m.flowIndex, i < m.s.flows.count {
            let f = m.s.flows[i]
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    TextField("Название", text: bind(\.name, "")).font(.system(size: 14, weight: .semibold)).fieldBox()
                    TextField("Группа", text: bind(\.group, "")).fieldBox().frame(width: 130)
                    if m.runningFlow == f.id { Button { m.stopFlow() } label: { Label("Стоп", systemImage: "stop.circle").foregroundStyle(gold).pill() }.buttonStyle(.plain) }
                    else { Button { m.run(f) } label: { Label("Запустить", systemImage: "play.circle").font(.system(size: 13, weight: .semibold)).foregroundStyle(good).padding(.horizontal, 13).padding(.vertical, 9).background(good.opacity(0.16), in: Capsule()) }.buttonStyle(.plain) }
                    Button { m.snapshot(); m.s.flows.removeAll { $0.id == f.id }; m.flowID = m.s.flows.first?.id; m.nodeID = nil } label: { Image(systemName: "trash").foregroundStyle(bad).padding(9).background(bad.opacity(0.15), in: Circle()) }.buttonStyle(.plain).accessibilityLabel("Удалить команду")
                }.padding(12)
                Divider().opacity(0.4)
                HStack(spacing: 7) {
                    tool("Узлы", m.palette ? "xmark" : "plus") { m.palette.toggle() }; tool("Автораскладка", "square.grid.2x2") { m.edit { $0.arrange() }; m.pan = .zero }
                    Button { m.undoEdit() } label: { Image(systemName: "arrow.uturn.backward").padding(7) }.buttonStyle(.plain).disabled(m.undo.isEmpty).accessibilityLabel("Отменить"); Button { m.redoEdit() } label: { Image(systemName: "arrow.uturn.forward").padding(7) }.buttonStyle(.plain).disabled(m.redo.isEmpty).accessibilityLabel("Вернуть")
                    Spacer(); Button { m.zoom = max(0.5, m.zoom - 0.15) } label: { Image(systemName: "minus").padding(7) }.buttonStyle(.plain).accessibilityLabel("Мельче"); Text("\(Int(m.zoom * 100))%").font(.caption).monospacedDigit(); Button { m.zoom = min(1.6, m.zoom + 0.15) } label: { Image(systemName: "plus").padding(7) }.buttonStyle(.plain).accessibilityLabel("Крупнее")
                }.padding(.horizontal, 12).padding(.vertical, 8)
                Divider().opacity(0.4)
                HStack(spacing: 0) { if m.palette { paletteView.frame(width: 210) }; canvas(f) }
            }.glass().clipShape(RoundedRectangle(cornerRadius: 20))
        } else { VStack(spacing: 10) { Image(systemName: "point.topleft.down.to.point.bottomright.curvepath").font(.largeTitle); Text("Создай команду кнопкой «+» или возьми готовую в Мастерской") }.foregroundStyle(.white.opacity(0.5)).frame(maxWidth: .infinity, maxHeight: .infinity).glass() }
    }
    func bind(_ k: WritableKeyPath<Flow, String>, _ d: String) -> Binding<String> { Binding(get: { m.flowIndex.map { m.s.flows[$0][keyPath: k] } ?? d }, set: { if let i = m.flowIndex { m.s.flows[i][keyPath: k] = $0 } }) }
    var paletteView: some View {
        ScrollView { VStack(alignment: .leading, spacing: 5) { ForEach(NodeGroup.allCases, id: \.self) { g in
            Text(g.rawValue).font(.system(size: 11, weight: .bold)).foregroundStyle(tint(g)).padding(.top, 8)
            ForEach(NodeKind.allCases.filter { $0.info.group == g }) { k in Button { m.addNode(k) } label: { Label(k.info.title, systemImage: k.info.icon).font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading).padding(8).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9)).contentShape(Rectangle()) }.buttonStyle(.plain) }
        } }.padding(12) }.background(.black.opacity(0.2))
    }
    func tint(_ g: NodeGroup) -> Color { g == .trigger ? good : g == .flow ? gold : .white }
    func canvas(_ f: Flow) -> some View {
        GeometryReader { geo in
            let o = CGPoint(x: geo.size.width / 2 + m.pan.width, y: 56 + m.pan.height), z = m.zoom
            let at: (Node) -> CGPoint = { .init(x: o.x + $0.x * z, y: o.y + $0.y * z) }
            let port: (Node, Int) -> CGPoint = { n, p in let c = at(n); return .init(x: c.x + (n.kind.ports.count == 2 ? (p == 0 ? -46 : 46) : 0) * z, y: c.y + size.height / 2 * z) }
            ZStack {
                Canvas { g, s in
                    let step = 24 * z; var x = o.x.truncatingRemainder(dividingBy: step)
                    while x < s.width { var y = o.y.truncatingRemainder(dividingBy: step); while y < s.height { g.fill(Path(ellipseIn: .init(x: x, y: y, width: 1.4, height: 1.4)), with: .color(.white.opacity(0.13))); y += step }; x += step }
                    func wire(_ a: CGPoint, _ b: CGPoint, _ c: Color, _ w: Double) { var p = Path(); let mid = (a.y + b.y) / 2; p.move(to: a); p.addCurve(to: b, control1: .init(x: a.x, y: max(mid, a.y + 20)), control2: .init(x: b.x, y: min(mid, b.y - 20))); g.stroke(p, with: .color(c), style: .init(lineWidth: w, lineCap: .round)) }
                    for l in f.links { if let a = f.nodes.first(where: { $0.id == l.from }), let b = f.nodes.first(where: { $0.id == l.to }) { let c = at(b); wire(port(a, l.port), .init(x: c.x, y: c.y - size.height / 2 * z), m.active.contains(l.to) ? good : .white.opacity(0.4), 1.8) } }
                    if let d = m.dragFrom, let n = f.nodes.first(where: { $0.id == d.id }) { wire(port(n, d.port), d.at, gold, 2) }
                }
                .contentShape(Rectangle()).onTapGesture { m.nodeID = nil }
                .gesture(DragGesture().onChanged { v in if m.panStart == nil { m.panStart = m.pan }; m.pan = .init(width: m.panStart!.width + v.translation.width, height: m.panStart!.height + v.translation.height) }.onEnded { _ in m.panStart = nil })
                ForEach(f.nodes) { n in
                    block(n).scaleEffect(z).position(at(n)).onTapGesture { m.nodeID = n.id }
                        .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("canvas")).onChanged { v in
                            guard let i = m.flowIndex, let j = m.s.flows[i].nodes.firstIndex(where: { $0.id == n.id }) else { return }
                            if m.dragStart == nil { m.snapshot(); m.dragStart = .init(x: n.x, y: n.y); m.nodeID = n.id }
                            m.s.flows[i].nodes[j].x = m.dragStart!.x + v.translation.width / z; m.s.flows[i].nodes[j].y = m.dragStart!.y + v.translation.height / z
                        }.onEnded { _ in m.dragStart = nil })
                    ForEach(0..<n.kind.ports.count, id: \.self) { p in
                        Circle().fill(n.kind.ports.count == 2 ? (p == 0 ? good : bad) : .white).frame(width: 10, height: 10).frame(width: 26, height: 22).contentShape(Rectangle()).position(port(n, p)).help("Потяни к другому блоку")
                            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("canvas")).onChanged { m.dragFrom = (n.id, p, $0.location) }.onEnded { v in
                                m.dragFrom = nil
                                if let t = f.nodes.last(where: { let c = at($0); return abs(c.x - v.location.x) < size.width / 2 * z + 8 && abs(c.y - v.location.y) < size.height / 2 * z + 12 }) { m.connect(n.id, p, t.id) }
                            })
                    }
                }
                ForEach(f.links.filter { $0.from == m.nodeID || $0.to == m.nodeID }) { l in if let a = f.nodes.first(where: { $0.id == l.from }), let b = f.nodes.first(where: { $0.id == l.to }) {
                    let s = port(a, l.port), e = at(b)
                    Button { m.edit { $0.links.removeAll { $0.id == l.id } } } label: { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.black).frame(width: 16, height: 16).background(.white, in: Circle()) }.buttonStyle(.plain).help("Убрать связь").accessibilityLabel("Убрать связь").position(x: (s.x + e.x) / 2, y: (s.y + e.y - size.height / 2 * z) / 2) } }
                VStack { Spacer(); inspector(f) }
            }.coordinateSpace(name: "canvas").clipped()
        }
    }
    func block(_ n: Node) -> some View {
        let i = n.kind.info, c = tint(i.group), on = m.active.contains(n.id)
        return VStack(alignment: .leading, spacing: 4) {
            Label { Text(i.title).font(.system(size: 12, weight: .semibold)).lineLimit(1) } icon: { Image(systemName: i.icon).font(.system(size: 11)).foregroundStyle(c) }
            if n.kind.ports.count == 2 { HStack { Text(n.kind.ports[0]).foregroundStyle(good); Spacer(); Text(n.value).foregroundStyle(.white.opacity(0.6)).lineLimit(1); Spacer(); Text(n.kind.ports[1]).foregroundStyle(bad) }.font(.system(size: 10)) }
            else { Text(n.value.isEmpty ? (i.hint.isEmpty ? " " : "не заполнено") : n.value).font(.system(size: 10.5)).foregroundStyle(n.kind == .hotkey && (Keys.problem(n.value) != nil || m.keyBusy.contains(n.id)) ? bad : .white.opacity(0.55)).lineLimit(1) }
        }.padding(.horizontal, 12).frame(width: size.width, height: size.height, alignment: .leading)
            .background(Color(red: 0.17, green: 0.175, blue: 0.2), in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).fill(c.opacity(i.group == .action ? 0.02 : 0.08)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? good : m.nodeID == n.id ? .white : c.opacity(i.group == .action ? 0.2 : 0.4), lineWidth: on || m.nodeID == n.id ? 2 : 1)).shadow(color: on ? good.opacity(0.6) : .black.opacity(0.3), radius: on ? 12 : 5)
    }
    @ViewBuilder func inspector(_ f: Flow) -> some View {
        if let n = f.nodes.first(where: { $0.id == m.nodeID }) {
            HStack(spacing: 10) {
                Label(n.kind.info.title, systemImage: n.kind.info.icon).font(.system(size: 12, weight: .semibold)).fixedSize()
                if n.kind == .hotkey {
                    Button { m.recording = m.recording == n.id ? nil : n.id } label: { Text(m.recording == n.id ? "Нажми клавишу… (Esc — отмена)" : n.value.isEmpty ? "Записать клавишу" : "\(n.value)   ·   изменить").font(.system(size: 12.5, weight: .semibold)).pill(true) }.buttonStyle(.plain)
                    if m.recording != n.id, let e = Keys.problem(n.value) ?? (m.keyBusy.contains(n.id) ? "Эта клавиша уже занята" : nil) { Text(e).font(.system(size: 11.5)).foregroundStyle(bad) }
                    Spacer()
                } else if !n.kind.info.hint.isEmpty {
                    TextField(n.kind.info.hint, text: Binding(get: { n.value }, set: { v in if let i = m.flowIndex, let j = m.s.flows[i].nodes.firstIndex(where: { $0.id == n.id }) { m.s.flows[i].nodes[j].value = v } })).fieldBox()
                } else { Spacer() }
                if n.kind == .openFile { Button("Выбрать…") { let p = NSOpenPanel(); if p.runModal() == .OK, let u = p.url { m.edit { f in if let j = f.nodes.firstIndex(where: { $0.id == n.id }) { f.nodes[j].value = u.path } } } } }
                Button { m.deleteNode(n.id) } label: { Image(systemName: "trash").foregroundStyle(bad) }.buttonStyle(.plain).accessibilityLabel("Удалить блок")
            }.padding(11).background(Color(red: 0.13, green: 0.13, blue: 0.16), in: RoundedRectangle(cornerRadius: 15)).overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.18))).padding(12)
        }
    }
    func store() {
        let p = NSSavePanel(); p.nameFieldStringValue = "Команды Астры.json"; p.allowedContentTypes = [.json]
        if p.runModal() == .OK, let u = p.url { do { try JSONEncoder().encode(m.s.flows).write(to: u) } catch { m.answer("Не получилось сохранить файл.") } }
    }
    func load() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.json]
        guard p.runModal() == .OK, let u = p.url else { return }
        guard let d = try? Data(contentsOf: u), let f = try? JSONDecoder().decode([Flow].self, from: d) else { m.answer("Это не похоже на файл с командами."); return }
        m.snapshot(); m.s.flows += f.map { var x = Templates.fresh($0); x.on = false; return x } // чужие команды сначала выключены
    }
}

// MARK: Мастерская
struct WorkshopView: View {
    @ObservedObject var m: AppModel
    func chip(_ t: String, _ on: Bool, _ f: @escaping () -> Void) -> some View { Button(action: f) { Text(t).font(.system(size: 12, weight: .semibold)).foregroundStyle(on ? .black : .white).padding(.horizontal, 12).padding(.vertical, 6).background(.white.opacity(on ? 1 : 0.12), in: Capsule()) }.buttonStyle(.plain) }
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 16) {
            HStack { Text("Образы").font(.system(size: 24, weight: .bold)); Spacer(); Button { m.loadModel() } label: { Label("Загрузить свою 3D-модель", systemImage: "square.and.arrow.down").font(.system(size: 12.5, weight: .semibold)).pill(true) }.buttonStyle(.plain) }
            if Persona.styles[m.s.persona] != nil { VStack(alignment: .leading, spacing: 12) {
                Text("Гардероб").font(.system(size: 16, weight: .bold))
                ForEach(Wear.rows, id: \.0) { row in HStack(spacing: 8) {
                    Text(row.0).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).frame(width: 82, alignment: .leading)
                    if row.0 == "Одежда" { chip("Куртка", !Wear.tops.contains { m.s.wear.contains($0.rawValue) }) { Wear.tops.forEach { m.wear($0, false) } } }
                    ForEach(row.1) { w in chip(w.title, m.s.wear.contains(w.rawValue)) { m.wear(w, !m.s.wear.contains(w.rawValue)) } }
                } }
                HStack(spacing: 8) { Text("Цвет").font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).frame(width: 82, alignment: .leading); ForEach(Wear.dyes, id: \.0) { d in chip(d.1, m.s.dye == d.0) { m.s.dye = d.0 } } }
                HStack(spacing: 8) { chip("Снег", m.s.snow) { m.s.snow.toggle() }; Text("Поводи курсором по голове, чтобы погладить Мию").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5)) }
            }.frame(maxWidth: .infinity, alignment: .leading).card() }
            LazyVGrid(columns: Array(repeating: .init(spacing: 14), count: 3), spacing: 14) { ForEach(Persona.all) { p in
                Button { m.become(p) } label: { VStack(spacing: 8) { PersonaView(id: p.id, fps: 15).frame(height: 170); Text(p.title).font(.system(size: 14, weight: .semibold)); Text(m.s.persona == p.id ? "Выбран" : p.id == "mine" && !PetFiles.hasMine ? "Загрузить .vrm" : "Выбрать").font(.system(size: 12, weight: .semibold)).foregroundStyle(m.s.persona == p.id ? .black : .white).padding(.horizontal, 14).padding(.vertical, 6).background(.white.opacity(m.s.persona == p.id ? 1 : 0.12), in: Capsule()) }.padding(14).frame(maxWidth: .infinity).glass().contentShape(Rectangle()) }.buttonStyle(.plain) } }
            Text("Готовые команды").font(.system(size: 24, weight: .bold)).padding(.top, 8)
            LazyVGrid(columns: Array(repeating: .init(spacing: 14), count: 3), spacing: 14) { ForEach(Templates.all, id: \.0.id) { t in
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: t.1).font(.system(size: 18)).frame(width: 40, height: 40).background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                    Text(t.0.name).font(.system(size: 14, weight: .semibold)); Text(t.2).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).lineLimit(2).frame(height: 32, alignment: .top)
                    Button { m.addFlow(Templates.fresh(t.0)); m.tab = 2 } label: { Text("Добавить").font(.system(size: 12, weight: .semibold)).pill() }.buttonStyle(.plain)
                }.card() } }
        }.padding(24) }
    }
}

struct SettingsView: View {
    @ObservedObject var m: AppModel
    let voices = Speaker.voices()
    func line<V: View>(_ t: String, @ViewBuilder _ v: () -> V) -> some View { HStack { Text(t).frame(width: 170, alignment: .leading); v() } }
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 14) {
            Text("Настройки").font(.system(size: 24, weight: .bold))
            VStack(spacing: 10) {
                line("Имя помощника") { TextField("Луна", text: $m.s.name).fieldBox() }; line("Характер") { TextField("дерзкая, добрая, как пират…", text: $m.s.style).fieldBox() }
                line("Как звать тебя") { TextField("Твоё имя", text: $m.s.userName).fieldBox() }; line("Город для погоды") { TextField("Ташкент", text: $m.s.city).fieldBox().onSubmit { m.refreshWeather() } }
                line("Валюта к доллару") { TextField("RUB, UZS, EUR…", text: $m.s.currency).fieldBox().onSubmit { m.refreshRates() } }; line("Размер персонажа") { Slider(value: $m.s.size, in: 0.6...1.5) }
            }.card()
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Говорить вслух", isOn: $m.s.speak).toggleStyle(.switch)
                Toggle("3D-персонаж сам гуляет и сидит на окнах", isOn: $m.s.roam).toggleStyle(.switch)
                Toggle("Сама ходит к иконкам, нажимает и печатает", isOn: $m.s.hands).toggleStyle(.switch)
                Picker("Голос", selection: $m.s.voice) { Text("Автоматически").tag(""); ForEach(voices, id: \.identifier) { Text(Speaker.title($0)).tag($0.identifier) } }
                HStack(spacing: 6) { ForEach(VoiceStyle.all, id: \.title) { v in
                    Button { m.s.pitch = v.pitch; m.s.rate = v.rate; m.speaker.say("Приветик! Ну что, чем займёмся сегодня?", voice: m.s.voice, pitch: v.pitch, rate: v.rate) } label: { Text(v.title).font(.system(size: 12, weight: .medium)).pill(m.s.pitch == v.pitch && m.s.rate == v.rate) }.buttonStyle(.plain) } }
                line("Тембр") { Slider(value: $m.s.pitch, in: 0.5...2) }; line("Скорость") { Slider(value: $m.s.rate, in: 0.35...0.65) }
                Button("Послушать") { m.speaker.say("Привет! Вот так я теперь звучу.", voice: m.s.voice, pitch: m.s.pitch, rate: m.s.rate) }
                Text("Другие голоса добавляются бесплатно: Системные настройки → Универсальный доступ → Устный контент → Системный голос. Потом перезапусти Астру.").font(.caption).foregroundStyle(.white.opacity(0.55))
            }.card()
            VStack(alignment: .leading, spacing: 10) {
                Text("Подключения").font(.system(size: 16, weight: .bold))
                TimelineView(.periodic(from: .now, by: 2)) { _ in VStack(spacing: 9) {
                    ForEach(Apps.Access.allCases) { a in HStack(spacing: 10) {
                        Image(systemName: a.on ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(a.on ? good : .orange)
                        VStack(alignment: .leading, spacing: 1) { Text(a.rawValue).font(.system(size: 13, weight: .semibold)); Text(a.why).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)) }
                        Spacer(); if a.on { Text("Включено").font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)) } else { Button("Включить") { a.ask() } } } }
                    if !Apps.Access.allCases.allSatisfy(\.on) { HStack { Text("В настройках Mac уже включено, а здесь нет? Перезапусти Астру.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)); Spacer(); Button("Перезапустить") { Apps.relaunch() } } }
                    HStack(spacing: 10) { Image(systemName: "paperplane.fill").foregroundStyle(good)
                        VStack(alignment: .leading, spacing: 1) { Text("Telegram").font(.system(size: 13, weight: .semibold)); Text("Мия находит людей, показывает текст и отправляет после твоего «да». Аккаунт: \(Apps.account)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)) }; Spacer() }
                } }
            }.card()
            VStack(alignment: .leading, spacing: 10) {
                Picker("Модель для разговора", selection: $m.s.model) { ForEach(m.models) { Text($0.id + ($0.thinks ? " (думает дольше)" : "")).tag($0.id) } }
                HStack { Button("Обновить список") { m.refreshModels() }; Button("Очистить переписку", role: .destructive) { m.s.messages = [] } }
            }.card()
        }.frame(maxWidth: 760).frame(maxWidth: .infinity).padding(24) }
    }
}
