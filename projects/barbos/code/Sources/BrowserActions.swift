import Foundation
#if os(macOS)
import AppKit
#endif

extension Assistant {
    func openWebsite(_ address: String) {
        guard let url = BrowserLink.website(address) else { say("Назови адрес сайта, например youtube.com. Или скажи «найди» и поисковый запрос."); return }
        browse(url, title: "Открыть сайт", confirmation: "Открываю \(url.host ?? address).")
    }
    func searchInBrowser(_ text: String) {
        guard let url = BrowserLink.search(text) else { say("Что найти? Например: «найди упражнения с резинкой»."); return }
        browse(url, title: "Поиск в браузере", confirmation: "Поиск открыт. Результаты будут в браузере.")
    }
    func browse(_ url: URL, title: String, confirmation: String) {
        #if os(macOS)
        let preferred = data.preferences.browser ?? "system"
        let ids = ["safari":"com.apple.Safari", "chrome":"com.google.Chrome"]
        if let id = ids[preferred] {
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { say("Выбранный браузер не найден. Выбери другой в настройках."); return }
            NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { running, error in
                Task { @MainActor in
                    let ok = running != nil && error == nil
                    self.rememberAction(title, detail: url.absoluteString + (ok ? " — запуск принят macOS" : " — ошибка открытия"), succeeded: ok)
                    self.say(ok ? confirmation : "Браузер не открылся: \(error?.localizedDescription ?? "нет подтверждения запуска").")
                }
            }
        } else {
            let ok = NSWorkspace.shared.open(url)
            rememberAction(title, detail: url.absoluteString + (ok ? " — передано браузеру" : " — ошибка открытия"), succeeded: ok)
            say(ok ? confirmation : "Система не смогла открыть браузер. Выбери Safari или Chrome в настройках.")
        }
        #else
        openURL(url)
        #endif
    }
}
