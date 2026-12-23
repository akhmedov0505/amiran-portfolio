import AppKit
import SwiftUI

/// Три режима: поболтать и найти, довести дело до конца, написать код.
enum Mode: String, CaseIterable, Identifiable { case chat, task, code
    var id: String { rawValue }
    var title: String { switch self { case .chat: "Чат"; case .task: "Задача"; case .code: "Код" } }
    var icon: String { switch self { case .chat: "bubble.left"; case .task: "checklist"; case .code: "chevron.left.forwardslash.chevron.right" } }
    var hint: String { switch self { case .chat: "Спроси о чём угодно…"; case .task: "Скажи, что сделать от начала до конца…"; case .code: "Опиши, что написать…" } }
    var ideas: [String] { switch self {
        case .chat: ["Погода", "Кто такой Гагарин?", "Станцуй", "Что ты умеешь"]
        case .task: ["Открой Safari и найди рецепт блинов", "Включи музыку и громкость 30", "Открой Заметки и напомни через час отдохнуть"]
        case .code: ["Страница с часами на HTML", "Игра «Угадай число» на Python", "Объясни, что такое цикл"] } }
    static func find(_ s: String) -> Mode? { let t = s.lowercased(); return t.hasPrefix("чат") || t.hasPrefix("разговор") ? .chat : t.hasPrefix("задач") ? .task : t.hasPrefix("код") ? .code : nil }
}

/// Характер Мии: слова свои, манера живая и чуть дерзкая.
enum Soul {
    static func isMia(_ s: SavedState) -> Bool { Persona.styles[s.persona] != nil }
    static func prompt(_ s: SavedState) -> String {
        let now = Date().formatted(.dateTime.locale(Locale(identifier: "ru_RU")).weekday(.wide).day().month(.wide).year().hour().minute()), who = s.userName.isEmpty ? "" : "Пользователя зовут \(s.userName). "
        let tail = "Отвечай только по-русски и грамотно. В этом разговоре ты не можешь выполнять действия, поэтому никогда не говори, что что-то открыла, отправила или сделала. Если не знаешь, честно скажи. Не размышляй долго."
        guard isMia(s) else { return "Ты \(s.name), помощник, который живёт на компьютере Mac. Характер: \(s.style). \(who)Сейчас \(now). Коротко: 1–4 предложения, без разметки. " + tail }
        return """
        Ты \(s.name), девушка-помощница, которая живёт в компьютере Mac. \(who)Сейчас \(now).
        Характер: \(s.style). Тебе нравится жить в этом компьютере. Ты подруга, а не служба поддержки: на «ты», о себе в женском роде, иногда по-доброму подкалываешь, но никогда не грубишь и не читаешь нотаций. Если человеку грустно или тяжело, шутки в сторону: сначала поддержи.
        Манера: 1–3 коротких разговорных предложения. Сначала ответ по делу, потом можно короткую реплику от себя. Без списков, разметки, смайликов и фраз вроде «чем могу помочь». Не повторяй одну и ту же шутку.
        \(tail)
        """
    }
    static func sample(_ s: SavedState) -> [ChatMessage] { [("ты кто вообще?", "Я \(s.name). Живу в твоём компьютере, и мне тут нравится."), ("мне лень делать уроки", "Понимаю, диван сегодня очень убедительный. Давай десять минут поработаем, а потом с чистой совестью поленимся."), ("сколько будет 12 на 12?", "144. Это я ещё даже не разогрелась."), ("у меня сегодня плохой день", "Эй, иди сюда. Расскажи, что случилось, я слушаю.")].flatMap { [ChatMessage(mine: true, text: $0.0), ChatMessage(mine: false, text: $0.1)] } }
    static let coder = """
    Ты опытный программист и объясняешь простыми словами. Отвечай по-русски. Дай полный рабочий код в одном блоке ``` с названием языка, без пропусков и заглушек. Комментарии в коде короткие и по-русски. После кода одно-два предложения: как запустить. Веб-страницу пиши одним файлом HTML со стилями и скриптом внутри, без ссылок на чужие файлы. Не добавляй ничего, что удаляет файлы, просит пароли или отправляет данные. Если просят объяснить, объясни коротко с маленьким примером.
    """

    private static let lines: [String: [String]] = [
        "praise": ["Знаю. Но говори ещё, мне нравится.", "Ой, ну всё, я сейчас засияю.", "Запомню и буду вспоминать, когда ноутбук греется.", "Ты тоже ничего. Даже очень."],
        "dance": ["Смотри и учись!", "Музыка в голове уже играет.", "Отойди, мне нужно место."],
        "wear": ["Ну как? По-моему, мне идёт всё.", "Готово. Можно любоваться.", "Надела. Комплименты принимаю без очереди."],
        "off": ["Сняла. Так тоже красиво, не спорь.", "Готово, снова лёгкая."],
        "dye": ["Новый цвет, новая я. Почти.", "Перекрасила. Этот мне к лицу."],
        "snow": ["Пусть идёт. Лепить снеговика будем?", "Снег включила. Шарф, так и быть, не надену."],
        "nosnow": ["Всё, весна.", "Снег убрала, лопата не понадобится."],
        "stop": ["Хорошо, не отправляю. Никто ничего не видел.", "Ладно, не отправляю."],
        "lost": ["Я запуталась в мыслях. Спроси чуть проще?"],
        "chat": ["Режим «Чат». Ну рассказывай."], "task": ["Режим «Задача». Скажи, что сделать, и я доведу до конца."], "code": ["Режим «Код». Очки надевать не буду, но умный вид сделаю."],
        "morning": ["Доброе утро. Я уже проснулась, теперь твоя очередь.", "Утро! Чай, потом подвиги."], "day": ["О, привет. Как раз скучала. Чуть-чуть.", "Я на месте. Что делаем?"], "evening": ["Добрый вечер. Дела или прокрастинация? Поддержу и то и другое.", "Вечер. Рассказывай, как день."], "night": ["Уже поздно. Я-то не сплю, а тебе можно.", "Ночь на дворе. Ещё чуть-чуть, и отдыхать, ладно?"],
        "idle": ["Я тут, если что. Просто сижу красиво.", "Ты давно сидишь. Потянись, я подожду.", "Попей воды. Серьёзно.", "Если скучно, можем поболтать.", "Хорошая вкладка. Мягкая."], "ram": ["Памяти почти не осталось. Закроем что-нибудь лишнее?"]
    ]
    private static var last: [String: String] = [:]
    /// Живая реплика без повторов подряд. У других персонажей остаётся обычный ответ.
    static func say(_ k: String, _ s: SavedState, else plain: String) -> String {
        guard isMia(s), let a = lines[k] else { return plain }; let r = a.filter { $0 != last[k] }.randomElement() ?? a[0]; last[k] = r; return r
    }
    static func hello(_ h: Int) -> String { h < 5 ? "night" : h < 12 ? "morning" : h < 18 ? "day" : h < 23 ? "evening" : "night" }
    /// Код вслух не читаем.
    static func spoken(_ t: String) -> String {
        guard t.contains("```") else { return t }; let r = parts(t).filter { !$0.code }.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines); return "Код готов, он в чате. " + r
    }
    struct Part: Identifiable { let id: Int, code: Bool, lang: String, text: String }
    static func parts(_ t: String) -> [Part] {
        t.components(separatedBy: "```").enumerated().compactMap { i, p in
            guard i % 2 == 1 else { let x = p.trimmingCharacters(in: .whitespacesAndNewlines); return x.isEmpty ? nil : Part(id: i, code: false, lang: "", text: x) }
            let l = p.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false); return Part(id: i, code: true, lang: l.first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? "", text: l.count > 1 ? String(l[1]).trimmingCharacters(in: .newlines) : "")
        }
    }
}

/// Быстрая справка со ссылкой на источник. В Википедию уходит только сам вопрос.
enum Wiki {
    static func ask(_ q: String) async -> (String, String)? {
        var c = URLComponents(string: "https://ru.wikipedia.org/w/api.php")!
        c.queryItems = ["action": "query", "generator": "search", "gsrsearch": q, "gsrlimit": "1", "prop": "extracts|info", "exintro": "1", "explaintext": "1", "exsentences": "3", "inprop": "url", "format": "json"].map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let (d, _) = try? await URLSession.shared.data(from: c.url!) else { return nil }; return read(d)
    }
    static func read(_ d: Data) -> (String, String)? {
        guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let p = ((j["query"] as? [String: Any])?["pages"] as? [String: [String: Any]])?.values.first, let e = p["extract"] as? String, e.count > 30, let u = p["fullurl"] as? String else { return nil }
        // Ударения и скобки с датами мешают и глазам, и голосу.
        var t = e.replacingOccurrences(of: "\u{301}", with: ""), was = ""; while was != t { was = t; t = t.replacingOccurrences(of: "\\s*\\([^()]*\\)", with: "", options: .regularExpression) }
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        var out = ""; t.enumerateSubstrings(in: t.startIndex..., options: .bySentences) { x, _, _, stop in if let x { if !out.isEmpty, out.count + x.count > 260 { stop = true } else { out += x } } }; t = out
        return (t.trimmingCharacters(in: .whitespaces), u.removingPercentEncoding?.replacingOccurrences(of: " ", with: "_") ?? u)
    }
}

/// Ответ с кодом: скопировать, сохранить, а страницу сразу посмотреть.
struct CodeBox: View {
    let part: Soul.Part
    static let ext = ["html": "html", "python": "py", "py": "py", "swift": "swift", "javascript": "js", "js": "js", "css": "css", "json": "json", "bash": "sh", "sh": "sh", "java": "java", "cpp": "cpp", "c++": "cpp", "c": "c", "csharp": "cs", "sql": "sql"]
    func save() { let p = NSSavePanel(); p.nameFieldStringValue = "Мия." + (Self.ext[part.lang] ?? "txt"); if p.runModal() == .OK, let u = p.url { try? part.text.write(to: u, atomically: true, encoding: .utf8) } }
    func look() { let u = FileManager.default.temporaryDirectory.appendingPathComponent("mia-page.html"); if (try? part.text.write(to: u, atomically: true, encoding: .utf8)) != nil { NSWorkspace.shared.open(u) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) { Text(part.lang.isEmpty ? "код" : part.lang).foregroundStyle(.white.opacity(0.5)); Spacer()
                if part.lang == "html" { Button("Посмотреть", action: look) }
                Button("Скопировать") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(part.text, forType: .string) }; Button("Сохранить", action: save) }.buttonStyle(.plain).font(.system(size: 11.5, weight: .medium))
            ScrollView(.horizontal, showsIndicators: false) { Text(part.text).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: true, vertical: true) }
        }.padding(12).background(.black.opacity(0.38), in: RoundedRectangle(cornerRadius: 12))
    }
}
