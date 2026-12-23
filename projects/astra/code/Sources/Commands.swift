import Foundation

enum Action: Equatable {
    case openApp(String), closeApp(String), openSite(String), search(String), youtube(String)
    case volume(Int), volumeBy(Int), music(String)
    case remind(String, Date), note(String), showNotes, findFile(String), weather(String?)
    case press(String, String?), type(String), hide(String?), apps, folder(String), telegram(String?, String), screenshot, screensaver
    case wear(String, Bool), undress, dye(String), snow(Bool), praise
    case mode(String), wiki(String)
    case time, date, stats, dance, help
}

func groups(_ pattern: String, _ s: String) -> [String]? {
    guard let r = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
          let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
    return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
}

let siteAliases: [String: String] = [
    "ютуб": "https://www.youtube.com", "ютюб": "https://www.youtube.com", "youtube": "https://www.youtube.com",
    "инстаграм": "https://www.instagram.com", "инстаграмм": "https://www.instagram.com", "instagram": "https://www.instagram.com", "инсту": "https://www.instagram.com",
    "гугл": "https://www.google.com", "google": "https://www.google.com", "яндекс": "https://ya.ru",
    "вк": "https://vk.com", "вконтакте": "https://vk.com", "тикток": "https://www.tiktok.com", "tiktok": "https://www.tiktok.com",
    "википедию": "https://ru.wikipedia.org", "википедия": "https://ru.wikipedia.org", "гитхаб": "https://github.com",
    "чат гпт": "https://chatgpt.com", "клод": "https://claude.ai", "переводчик": "https://translate.google.com", "пинтерест": "https://www.pinterest.com"
]

enum Parser {
    static let numbers = ["одну": 1, "один": 1, "две": 2, "два": 2, "три": 3, "четыре": 4, "пять": 5, "шесть": 6, "семь": 7, "восемь": 8,
                          "девять": 9, "десять": 10, "пятнадцать": 15, "двадцать": 20, "тридцать": 30, "сорок": 40, "пятьдесят": 50]
    static func number(_ s: String) -> Int? { Int(s) ?? numbers[s.lowercased()] }

    static func clean(_ raw: String, name: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = NSRegularExpression.escapedPattern(for: name)
        for p in ["^(эй|привет|слушай|окей|ок)?[ ,]*(\(n)|астра)[ ,.!:]+", "^(пожалуйста|слушай|давай)[ ,]+", "^(можешь|можете)[ ,]+(мне[ ,]+)?(пожалуйста[ ,]+)?", "[ ,]+пожалуйста[.!?]*$", "[.!?]+$"] {
            s = s.replacingOccurrences(of: p, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    static func parse(_ s: String, now: Date = Date()) -> Action? {
        let low = s.lowercased()
        if let r = reminder(s, now: now) { return r }
        if let g = groups("^(?:(?:включи|поставь|переключись (?:на|в)|перейди в|давай) )?режим[е]?[ «\"]+([а-яё]+)[»\"]?$", s), let m = Mode.find(g[1]) { return .mode(m.rawValue) }
        if groups("^(что ты умеешь|помощь|команды)$", low) != nil { return .help }
        if groups("^(станцуй|потанцуй|танцуй|танец)", low) != nil { return .dance }
        if groups("^(сколько (сейчас )?времени|который (сейчас )?час|время)$", low) != nil { return .time }
        if groups("^(какое сегодня число|какой сегодня день( недели)?|какая сегодня дата|дата)$", low) != nil { return .date }
        if groups("^(как (там )?(компьютер|ноутбук|мак)|нагрузка|состояние (компьютера|ноутбука|системы)|сколько памяти)", low) != nil { return .stats }
        if groups("^(покажи|открой|прочитай|какие)( мои| у меня)? заметки$", low) != nil, !low.hasPrefix("открой") { return .showNotes }
        if let g = groups("^(?:запиши|создай заметку|сделай заметку|добавь заметку|заметка)[ :,]+(?:что )?(.+)$", s) { return .note(g[1]) }
        if let g = groups("погод\\S*(?: (?:сейчас|сегодня))?(?: (?:в|во) (?:городе )?([\\p{L}\\- ]+?))?(?: (?:сейчас|сегодня))?$", s) { return .weather(g[1].isEmpty ? nil : g[1]) }
        if low.contains("громкост") || low.contains("звук") {
            if let g = groups("(\\d{1,3})", low), let n = Int(g[1]) { return .volume(min(100, n)) }
            if groups("выключи|убери|отключи", low) != nil { return .volume(0) }
            if groups("включи", low) != nil { return .volume(40) }
            if groups("тише|меньше|уменьш|убав", low) != nil { return .volumeBy(-15) }
            if groups("громче|больше|увелич|прибав", low) != nil { return .volumeBy(15) }
        }
        if groups("^(сделай )?(по)?громче$", low) != nil { return .volumeBy(15) }
        if groups("^(сделай )?(по)?тише$", low) != nil { return .volumeBy(-15) }
        if groups("^(включи|запусти|продолжи|играй) (музык\\S*|песн\\S*|трек)$", low) != nil { return .music("play") }
        if groups("^((выключи|останови|поставь на паузу) (музык\\S*|песн\\S*|трек)|пауза)$", low) != nil { return .music("pause") }
        if groups("^((включи )?следующ\\S+ (песн\\S*|трек)|переключи (песн\\S*|трек))$", low) != nil { return .music("next") }
        if groups("^(включи )?предыдущ\\S+ (песн\\S*|трек)$", low) != nil { return .music("previous") }
        if let g = groups("^(?:открой|зайди на|включи)(?: на)? (?:ютуб|ютюб|youtube)(?:е)?(?: и)? (?:найди|включи|поищи) (.+)$", s) { return .youtube(g[1]) }
        if let g = groups("^(?:найди|включи|поищи) (?:на|в) (?:ютубе?|ютюбе?|youtube) (.+)$", s) { return .youtube(g[1]) }
        if let g = groups("^(?:найди|поищи|где)(?: мой| мне)? (?:файл|документ|презентаци\\S*|фото|картинку)(?: (?:про|по|с названием|под названием))? (.+)$", s) { return .findFile(g[1]) }
        if let g = groups("^(?:найди|поищи|загугли|погугли)(?: (?:в|на) (?:интернете|гугле|google|сети))?(?: мне)? (.+)$", s) { return .search(g[1]) }
        // Гардероб Мии
        if let g = groups("^(надень|одень|сними)(?: с себя)? (.+)$", s) {
            if groups("^(все|всё)$", g[2].lowercased()) != nil { return .undress }
            if let c = Wear.dyes.first(where: { groups($0.2, g[2].lowercased()) != nil }), groups("куртк", g[2].lowercased()) != nil { return .dye(c.0) }
            if let w = Wear.find(g[2]) { return .wear(w.rawValue, g[1].lowercased() != "сними") }
        }
        if groups("(куртк|одежд|худи|свитер|плать|юбк|пижам)", low) != nil, groups("^(покрась|перекрась|сделай|поменяй|смени)", low) != nil, let c = Wear.dyes.first(where: { groups($0.2, low) != nil }) { return .dye(c.0) }
        if let g = groups("^(включи|сделай|пусти|выключи|убери|останови) снег$", low) { return .snow(["включи", "сделай", "пусти"].contains(g[1])) }
        if groups("^(ты )?(умница|молодец|хорошая|красивая|милая|лучшая|я тебя люблю|обнимаю)( ты)?$", low) != nil { return .praise }
        // Telegram: «напиши в телеграм @ник привет», «напиши в телеграм Маме: привет», «открой чат @ник»
        let tg = "(?:телеграмм?е?|телеге|телегу|телеграма?|telegram)"
        if let g = groups("^(?:напиши|отправь|подготовь)(?: мне)?(?: сообщение)? (?:в|через) \(tg)(?: (@[A-Za-z]\\w{3,31}))?(?:[ ,]*[:,]| ) *(.+)$", s) {
            if !g[1].isEmpty { return .telegram(g[1], g[2]) }
            if let h = groups("^([^:]{2,40}): *(.+)$", g[2]), !h[2].hasPrefix("//") { return .telegram(h[1], h[2]) }; return .telegram(nil, g[2])
        }
        if let g = groups("^(?:напиши|отправь)(?: сообщение)? (@[A-Za-z]\\w{3,31})(?: (?:в|через) \(tg))?[ ,:]+(.+)$", s) { return .telegram(g[1], g[2]) }
        if let g = groups("^(?:открой|покажи) (?:чат|переписку|канал)(?: с| в \(tg)?)? (@[A-Za-z]\\w{3,31})$", s) { return .telegram(g[1], "") }
        // Любая программа: «в Safari нажми Новая вкладка», «нажми Сохранить в Word», «нажми Сохранить»
        if let g = groups("^(?:в|во) (.+?) (?:нажми|выбери)(?: на)?(?: кнопку| пункт)? (.+)$", s) { return .press(g[2], g[1]) }
        if let g = groups("^(?:нажми|выбери)(?: на)?(?: кнопку| пункт)? (.+)$", s) {
            if let h = groups("^(.+) (?:в|во) (?:программе )?(.+)$", g[1]), Mac.findApp(h[2]) != nil { return .press(h[1], h[2]) }; return .press(g[1], nil)
        }
        if let g = groups("^(?:напечатай|введи|вставь текст)[ :]+(.+)$", s) { return .type(g[1]) }
        if groups("^(сверни|спрячь|убери) (всё|все|все окна|все программы)$", low) != nil { return .hide(nil) }
        if let g = groups("^(?:сверни|спрячь) (?:программу |окно )?(.+)$", s) { return .hide(g[1]) }
        if groups("^(что (сейчас )?(открыто|запущено)|(какие|покажи) (открытые )?программы( открыты| запущены)?)$", low) != nil { return .apps }
        if groups("^(сделай |сними )?(скриншот|снимок экрана|скрин)$", low) != nil { return .screenshot }
        if groups("^(заблокируй (экран|ноутбук|компьютер)|включи заставку)$", low) != nil { return .screensaver }
        if let g = groups("^(?:открой|покажи) (?:папку (.+)|(загрузки|документы|рабочий стол))$", s) { return .folder(g[1].isEmpty ? g[2] : g[1]) }
        if let g = groups("^(?:переключись|перейди) (?:на|в) (.+)$", s) { return .openApp(g[1]) }
        if let g = groups("^(?:закрой|выключи) (?:программу |приложение )?(.+)$", s) { return .closeApp(g[1]) }
        if let g = groups("^(?:открой|запусти|включи|зайди (?:в|на)) (?:мне )?(?:программу |приложение |сайт )?(.+)$", s) {
            let t = g[1], k = t.lowercased()
            if let u = siteAliases[k] { return .openSite(u) }
            if groups("^(https?://)?[\\p{L}\\d\\-]+(\\.[\\p{L}\\d\\-]+)+(/\\S*)?$", t) != nil { return .openSite(t) }
            return .openApp(t)
        }
        if let g = groups("^(?:а )?(?:кто так(?:ой|ая|ие)|что такое|расскажи (?:мне )?(?:про|о|об)|найди (?:информацию|статью) (?:про|о|об)) (.{2,80}?)[?.!]*$", s), groups("^(себе|тебе|нас|нам|мне)( |$)", g[1]) == nil { return .wiki(g[1]) }
        return nil
    }

    static func reminder(_ s: String, now: Date) -> Action? {
        let unit = "(секунд\\S*|минут\\S*|час\\S*|полчаса)"
        func secs(_ n: Int, _ u: String) -> Double { u.hasPrefix("сек") ? Double(n) : u.hasPrefix("мин") ? Double(n) * 60 : Double(n) * 3600 }
        if let g = groups("^(?:поставь |засеки |включи )?таймер на (\\S+ )?\(unit)$", s) {
            let u = g[2].lowercased()
            if u == "полчаса" { return .remind("Таймер закончился!", now + 1800) }
            let w = g[1].trimmingCharacters(in: .whitespaces)
            guard let n = w.isEmpty ? 1 : number(w), n > 0 else { return nil }
            return .remind("Таймер закончился!", now + secs(n, u))
        }
        guard let head = groups("^напомни(?:ть)?(?: мне)?[ ,]+(.+)$", s) else { return nil }
        let rest = head[1]
        func tidy(_ t: String) -> String {
            let r = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
            let x = r.replacingOccurrences(of: "^(что|о том,? что|чтобы|про) ", with: "", options: [.regularExpression, .caseInsensitive])
            return x.isEmpty ? "Напоминание!" : x
        }
        if let g = groups("через (?:(\\S+) )?\(unit)", rest) {
            let u = g[2].lowercased(), t = tidy(rest.replacingOccurrences(of: g[0], with: ""))
            if u == "полчаса" { return .remind(t, now + 1800) }
            guard let n = g[1].isEmpty ? 1 : number(g[1]), n > 0 else { return nil }
            return .remind(t, now + secs(n, u))
        }
        if let g = groups("(завтра )?(?:в|на) (\\d{1,2})(?:[:.](\\d{2}))?(?: час\\S*)?( утра| вечера| дня)?( завтра)?(?= |$)", rest), var h = Int(g[2]), h < 24 {
            let m = Int(g[3]) ?? 0
            guard m < 60 else { return nil }
            if (g[4] == " вечера" || g[4] == " дня"), h < 12 { h += 12 }
            var d = Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: now)!
            let tomorrow = !g[1].isEmpty || !g[5].isEmpty || rest.lowercased().contains("завтра")
            if tomorrow || d <= now { d = Calendar.current.date(byAdding: .day, value: 1, to: d)! }
            var t = rest.replacingOccurrences(of: g[0], with: "")
            t = t.replacingOccurrences(of: "завтра", with: "", options: .caseInsensitive)
            return .remind(tidy(t), d)
        }
        return nil
    }
}
