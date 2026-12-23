import Foundation
import AppKit

func fail(_ message: String) -> Never { fputs(message + "\n", stderr); exit(1) }
let arguments = Array(CommandLine.arguments.dropFirst())
guard let mode = arguments.first else { fail("Ожидается команда verify или stop.") }
if mode == "verify" {
    guard arguments.count == 2 else { fail("Укажи путь к Barbos.app.") }
    let app = URL(fileURLWithPath: arguments[1])
    let infoURL = app.appendingPathComponent("Contents/Info.plist")
    let manifestURL = app.appendingPathComponent("Contents/Resources/BUILD.json")
    do {
        let infoData = try Data(contentsOf: infoURL)
        guard let info = try PropertyListSerialization.propertyList(from: infoData, format: nil) as? [String:Any], info["CFBundleIdentifier"] as? String == "local.ars.barbos", info["CFBundleShortVersionString"] as? String == "0.8.0", info["CFBundleExecutable"] as? String == "Barbos" else { fail("Это не ожидаемая сборка Барбос 0.8.0.") }
        let manifestData = try Data(contentsOf: manifestURL)
        guard let manifest = try JSONSerialization.jsonObject(with: manifestData) as? [String:Any], manifest["version"] as? String == "0.8.0", let features = manifest["features"] as? [String], Set(["telegram", "onboarding", "wake-word", "browser", "phone-companion"]).isSubset(of: Set(features)), FileManager.default.isExecutableFile(atPath: app.appendingPathComponent("Contents/MacOS/Barbos").path) else { fail("Не хватает исполняемого файла или функций Telegram новой сборки.") }
        print("Проверено: Барбос 0.8.0, Telegram, голос, браузер и сообщения на iPhone.")
    } catch { fail("Не удалось проверить сборку: \(error.localizedDescription)") }
} else if mode == "stop" {
    func candidates() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { app in
            app.processIdentifier != ProcessInfo.processInfo.processIdentifier && (app.bundleIdentifier == "local.ars.barbos" || app.executableURL?.lastPathComponent == "Barbos")
        }
    }
    let apps = candidates()
    for app in apps {
        print("Закрываю Барбоса: \(app.bundleURL?.path ?? "путь не определён")")
        _ = app.terminate()
    }
    let until = Date().addingTimeInterval(10)
    while !candidates().isEmpty && Date() < until { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
    guard candidates().isEmpty else { fail("Барбос не завершился. В его меню выбери «Завершить Барбоса» или нажми ⌘Q, затем повтори установку. Принудительное завершение не выполнялось.") }
    print(apps.isEmpty ? "Запущенных копий Барбоса в этом сеансе не найдено." : "Старая запущенная версия завершена.")
} else { fail("Неизвестная команда установщика.") }
