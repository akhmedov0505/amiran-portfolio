import AppKit

/// Всё, что Астра может сделать с компьютером. Терминала, удаления файлов и отправки сообщений здесь намеренно нет.
enum Mac {
    static func norm(_ s: String) -> String {
        let l = s.lowercased().replacingOccurrences(of: "ё", with: "е")
        let t = l.applyingTransform(.toLatin, reverse: false)?.applyingTransform(.stripDiacritics, reverse: false) ?? l
        return t.filter { $0.isLetter || $0.isNumber }
    }
    static let appAliases = ["хром": "Google Chrome", "гугл хром": "Google Chrome", "сафари": "Safari", "телеграм": "Telegram", "телеграмм": "Telegram", "телегу": "Telegram",
        "ворд": "Microsoft Word", "эксель": "Microsoft Excel", "повер поинт": "Microsoft PowerPoint", "паверпоинт": "Microsoft PowerPoint", "фотошоп": "Adobe Photoshop 2026",
        "ватсап": "WhatsApp", "вотсап": "WhatsApp", "зум": "zoom.us", "дискорд": "Discord", "капкат": "CapCut", "блендер": "Blender", "клод": "Claude",
        "настройки": "System Settings", "заметки": "Notes", "калькулятор": "Calculator", "музыку": "Music", "почту": "Mail", "погоду": "Weather", "камеру": "Photo Booth",
        "карты": "Maps", "календарь": "Calendar", "фото": "Photos", "напоминания": "Reminders", "терминал": "Terminal", "финдер": "Finder", "сообщения": "Messages", "часы": "Clock"]

    static func apps() -> [(String, URL)] {
        let fm = FileManager.default, home = fm.homeDirectoryForCurrentUser.path
        var out: [(String, URL)] = [("Finder", URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))]
        if fm.fileExists(atPath: "/System/Cryptexes/App/System/Applications/Safari.app") { out.append(("Safari", URL(fileURLWithPath: "/System/Cryptexes/App/System/Applications/Safari.app"))) }
        for dir in ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", home + "/Applications"] {
            for f in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] {
                let p = dir + "/" + f
                if f.hasSuffix(".app") { out.append((String(f.dropLast(4)), URL(fileURLWithPath: p))) }
                else if dir == "/Applications" { // Adobe и похожие кладут программу во вложенную папку
                    for g in (try? fm.contentsOfDirectory(atPath: p)) ?? [] where g.hasSuffix(".app") { out.append((String(g.dropLast(4)), URL(fileURLWithPath: p + "/" + g))) }
                }
            }
        }
        return out
    }
    static func findApp(_ q: String) -> (String, URL)? {
        let want = norm(appAliases[q.lowercased()] ?? q)
        guard want.count >= 2 else { return nil }
        var best: (Int, String, URL)?
        for (name, url) in apps() {
            let shown = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            for n in [norm(name), norm(shown)] where !n.isEmpty {
                let score = n == want ? 100 : n.hasPrefix(want) ? 80 - min(30, n.count - want.count)
                    : (want.count >= 4 && n.contains(want)) ? 45 - min(20, n.count - want.count)
                    : (want.count >= 5 && n.hasPrefix(want.dropLast())) ? 40 : 0
                if score > (best?.0 ?? 0) { best = (score, shown, url) }
            }
        }
        return best.map { ($0.1, $0.2) }
    }
    static func openApp(_ q: String) -> String {
        guard let (n, u) = findApp(q) else { return "Не нашла программу «\(q)». Проверь название или скажи «найди в интернете \(q)»." }
        NSWorkspace.shared.openApplication(at: u, configuration: .init())
        return "Открываю \(n)!"
    }
    static func closeApp(_ q: String) -> String {
        guard let (n, u) = findApp(q) else { return "Не нашла программу «\(q)»." }
        guard let r = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL?.resolvingSymlinksInPath() == u.resolvingSymlinksInPath() }) else { return "\(n) и так закрыта." }
        // Обычное завершение: программа сама спросит про несохранённое.
        return r.terminate() ? "Закрываю \(n)." : "\(n) не захотела закрываться."
    }
    static func openSite(_ s: String) -> String {
        let t = s.contains("://") ? s : "https://" + s
        guard let u = URL(string: t), let h = u.host, ["http", "https"].contains(u.scheme?.lowercased() ?? "") else { return "Не похоже на адрес сайта: \(s)" }
        NSWorkspace.shared.open(u); return "Открываю \(h)."
    }
    static func query(_ base: String, _ key: String, _ q: String) {
        var c = URLComponents(string: base)!; c.queryItems = [.init(name: key, value: q)]
        NSWorkspace.shared.open(c.url!)
    }
    @discardableResult static func script(_ s: String) -> (String?, Bool) {
        var e: NSDictionary?
        let r = NSAppleScript(source: s)?.executeAndReturnError(&e)
        return (r?.stringValue, e == nil)
    }
    static func volume() -> Int { Int(script("output volume of (get volume settings) as text").0 ?? "") ?? 50 }
    static func setVolume(_ v: Int) -> String {
        let n = max(0, min(100, v))
        return script("set volume output volume \(n)").1 ? (n == 0 ? "Звук выключен." : "Громкость \(n)%.") : "Не получилось изменить громкость."
    }
    static func music(_ c: String) -> String {
        let spotify = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty
        let app = spotify ? "Spotify" : "Music"
        let verb = ["play": "play", "pause": "pause", "next": "next track", "previous": "previous track"][c] ?? "play"
        let ok = script("tell application \"\(app)\" to \(verb)").1
        if !ok { return "Не смогла управлять музыкой. Разреши Астре доступ: Системные настройки → Конфиденциальность → Автоматизация." }
        return ["play": "Включаю музыку!", "pause": "Поставила на паузу.", "next": "Следующий трек!", "previous": "Возвращаю прошлый трек."][c] ?? "Готово."
    }
    static func track() -> String {
        let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty ? "Music" : "Spotify"
        return script("tell application \"\(app)\" to return (name of current track) & \" — \" & (artist of current track)").0 ?? "Ничего не играет"
    }
    static func findFiles(_ q: String, done: @escaping ([URL]) -> Void) {
        DispatchQueue.global().async {
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
            p.arguments = ["-onlyin", NSHomeDirectory(), "-name", q]
            p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
            var out: [URL] = []
            if (try? p.run()) != nil {
                let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
                out = String(decoding: d, as: UTF8.self).split(separator: "\n").map(String.init)
                    .filter { !$0.contains("/Library/") && !$0.contains("/node_modules/") && !$0.contains("/.") }.prefix(6).map { URL(fileURLWithPath: $0) }
            }
            DispatchQueue.main.async { done(out) }
        }
    }
    private static var last: (UInt64, UInt64) = (0, 0)
    static func cpu() -> Double {
        var i = host_cpu_load_info(), c = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &i) { p in p.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &c) } }
        guard ok == KERN_SUCCESS else { return 0 }
        let t = i.cpu_ticks, idle = UInt64(t.2), all = UInt64(t.0) + UInt64(t.1) + idle + UInt64(t.3)
        let da = Double(all &- last.0), di = Double(idle &- last.1); last = (all, idle)
        return da > 0 ? max(0, min(1, 1 - di / da)) : 0
    }
    static func ram() -> Double {
        var i = vm_statistics64(), c = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &i) { p in p.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &c) } }
        guard ok == KERN_SUCCESS else { return 0 }
        let used = Double(UInt64(i.active_count) + UInt64(i.wire_count) + UInt64(i.compressor_page_count)) * Double(getpagesize())
        return min(1, used / Double(ProcessInfo.processInfo.physicalMemory))
    }
    static func freeDisk() -> String {
        let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return ByteCountFormatter.string(fromByteCount: v?.volumeAvailableCapacityForImportantUsage ?? 0, countStyle: .file)
    }
}

enum Weather {
    static func get(_ city: String) async -> String {
        guard !city.isEmpty else { return "Скажи город: например, «погода в Ташкенте», или впиши его в настройках." }
        do {
            var places: [[String: Any]] = []
            // «в Ташкенте» → пробуем и именительный падеж
            var names = [city]
            if let l = city.last, "еиу".contains(l) { let b = String(city.dropLast()); names += [b, b + "а", b + "ь"] }
            for n in names {
                var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
                c.queryItems = [.init(name: "name", value: n), .init(name: "count", value: "1"), .init(name: "language", value: "ru")]
                let (d, _) = try await URLSession.shared.data(from: c.url!)
                places = ((try JSONSerialization.jsonObject(with: d) as? [String: Any])?["results"] as? [[String: Any]]) ?? []
                if !places.isEmpty { break }
            }
            guard let p = places.first, let la = p["latitude"] as? Double, let lo = p["longitude"] as? Double else { return "Не нашла город «\(city)»." }
            let u = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(la)&longitude=\(lo)&current=temperature_2m,weather_code,wind_speed_10m&daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=auto&wind_speed_unit=ms")!
            let (d, _) = try await URLSession.shared.data(from: u)
            guard let j = try JSONSerialization.jsonObject(with: d) as? [String: Any], let cur = j["current"] as? [String: Any], let t = cur["temperature_2m"] as? Double else { return "Сервис погоды ответил непонятно. Попробуй позже." }
            let code = cur["weather_code"] as? Int ?? 0
            let sky = code == 0 ? "ясно" : code < 3 ? "переменная облачность" : code == 3 ? "пасмурно" : code < 50 ? "туман" : code < 60 ? "морось" : code < 70 ? "дождь" : code < 80 ? "снег" : code < 83 ? "ливень" : code < 90 ? "снегопад" : "гроза"
            var s = "\(p["name"] as? String ?? city): \(Int(t.rounded()))°, \(sky)"
            if let day = j["daily"] as? [String: Any], let hi = (day["temperature_2m_max"] as? [Double])?.first, let lw = (day["temperature_2m_min"] as? [Double])?.first { s += ". Сегодня от \(Int(lw.rounded()))° до \(Int(hi.rounded()))°" }
            return s + "."
        } catch { return "Не смогла узнать погоду: нет связи с сервисом." }
    }
}
