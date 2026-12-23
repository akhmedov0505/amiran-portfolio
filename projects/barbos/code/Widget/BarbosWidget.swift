import WidgetKit
import SwiftUI

struct BarbosEntry: TimelineEntry { let date: Date }
struct BarbosProvider: TimelineProvider {
    func placeholder(in context: Context) -> BarbosEntry { BarbosEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (BarbosEntry) -> Void) { completion(BarbosEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<BarbosEntry>) -> Void) { completion(Timeline(entries: [BarbosEntry(date: Date())], policy: .never)) }
}
struct BarbosWidgetView: View {
    var entry: BarbosEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Барбос", systemImage: "sparkles").font(.headline)
            Text("На связи, Арс").font(.caption).foregroundStyle(.secondary)
            HStack {
                Link(destination: URL(string: "barbos://voice")!) { Image(systemName: "mic.fill").padding(10).background(Color.blue.opacity(0.15), in: Circle()) }
                Link(destination: URL(string: "barbos://tasks")!) { Image(systemName: "checklist").padding(10).background(Color.blue.opacity(0.15), in: Circle()) }
            }
        }.containerBackground(.fill.tertiary, for: .widget).widgetURL(URL(string: "barbos://chat"))
    }
}
@main struct BarbosWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BarbosLauncher", provider: BarbosProvider()) { entry in BarbosWidgetView(entry: entry) }
            .configurationDisplayName("Барбос").description("Открыть голосовой разговор или задачи.").supportedFamilies([.systemSmall])
    }
}
