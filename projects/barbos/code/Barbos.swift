import SwiftUI

@main struct BarbosApp: App {
    @StateObject private var assistant = Assistant()
    var body: some Scene {
        WindowGroup(BuildInfo.windowTitle, id: "main") {
            ContentView(a: assistant)
            #if os(macOS)
                .frame(minWidth: 820, minHeight: 640)
            #endif
        }
        #if os(macOS)
        MenuBarExtra("Барбос", systemImage: assistant.listening && !assistant.wakeStandby ? "waveform" : "pawprint.fill") {
            BarbosMenu(a: assistant)
        }.menuBarExtraStyle(.window)
        #endif
    }
}
