import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Configuration (right-click widget → Edit "Shortcut Pad")

/// Names come from the host app, which writes `shortcuts list` into this
/// extension's container. Falls back to the defaults if the list is missing.
struct ShortcutNameOptions: DynamicOptionsProvider {
    func results() async throws -> [String] {
        let saved = ShortcutStore.load()
        return saved.isEmpty ? PadConfigIntent.defaults : saved
    }
}

struct PadConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Shortcut Pad"
    static let description = IntentDescription("Chọn 4 shortcut cho 4 ô của widget.")

    static let defaults = ["Close Finder & Preview", "Sleep", "Quit All App", "Quit App"]

    @Parameter(title: "Ô 1", default: "Close Finder & Preview", optionsProvider: ShortcutNameOptions())
    var slot1: String?
    @Parameter(title: "Ô 2", default: "Sleep", optionsProvider: ShortcutNameOptions())
    var slot2: String?
    @Parameter(title: "Ô 3", default: "Quit All App", optionsProvider: ShortcutNameOptions())
    var slot3: String?
    @Parameter(title: "Ô 4", default: "Quit App", optionsProvider: ShortcutNameOptions())
    var slot4: String?

    var names: [String] { [slot1, slot2, slot3, slot4].map { $0 ?? "" } }
}

enum ShortcutStore {
    static func load() -> [String] {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              let data = try? Data(contentsOf: base.appendingPathComponent("ShortcutPad/shortcuts.json")),
              let names = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return names
    }
}

// MARK: - Timeline

struct PadEntry: TimelineEntry {
    let date: Date
    let names: [String]
}

struct PadProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PadEntry {
        PadEntry(date: .now, names: PadConfigIntent.defaults)
    }

    func snapshot(for configuration: PadConfigIntent, in context: Context) async -> PadEntry {
        PadEntry(date: .now, names: configuration.names)
    }

    func timeline(for configuration: PadConfigIntent, in context: Context) async -> Timeline<PadEntry> {
        // Static content: only changes when the user edits the widget.
        Timeline(entries: [PadEntry(date: .now, names: configuration.names)], policy: .never)
    }
}

// MARK: - Look (dark, dark-green accents)

enum Palette {
    static let background = Color(red: 0.05, green: 0.08, blue: 0.06)
    static let tileTop = Color(red: 0.13, green: 0.42, blue: 0.24)
    static let tileBottom = Color(red: 0.08, green: 0.30, blue: 0.16)
    static let icon = Color(red: 0.62, green: 0.92, blue: 0.70)
    static let empty = Color.white.opacity(0.05)
}

/// A rough SF Symbol guess from the shortcut's name.
func symbol(for name: String) -> String {
    let n = name.lowercased()
    if n.contains("sleep") || n.contains("ngủ") { return "moon.zzz.fill" }
    if n.contains("finder") || n.contains("preview") { return "rectangle.on.rectangle.slash" }
    if n.contains("quit all") { return "xmark.square.fill" }
    if n.contains("quit") || n.contains("close") { return "xmark.app.fill" }
    if n.contains("lock") { return "lock.fill" }
    if n.contains("trash") { return "trash.fill" }
    if n.contains("dark") { return "circle.lefthalf.filled" }
    return "bolt.fill"
}

struct Tile: View {
    let name: String
    let compact: Bool

    /// .fullColor on the active desktop; .accented when another app is in
    /// front (seen in logs on macOS 27). Accented mode flattens each group of
    /// content to ONE solid tint and ignores opacity, so a filled tile and the
    /// text on it become the same colour. There: outline only, no fill;
    /// the icon goes to the accent group.
    @Environment(\.widgetRenderingMode) private var mode
    private var vibrant: Bool { mode != .fullColor }

    var body: some View {
        if name.isEmpty {
            if vibrant {
                Color.clear
            } else {
                RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous)
                    .fill(Palette.empty)
            }
        } else {
            Button(intent: RunShortcutIntent(name: name)) {
                VStack(alignment: .leading, spacing: compact ? 2 : 6) {
                    Image(systemName: symbol(for: name))
                        .font(.system(size: compact ? 13 : 17, weight: .semibold))
                        .foregroundStyle(vibrant ? Color.white : Palette.icon)
                        .widgetAccentable()
                    Spacer(minLength: 0)
                    Text(name)
                        .font(.system(size: compact ? 10 : 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(compact ? 2 : 2)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.leading)
                }
                .padding(compact ? 8 : 11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(tileBackground)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var tileBackground: some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous)
        if vibrant {
            shape.strokeBorder(Color.white, lineWidth: 1.5)
        } else {
            shape.fill(LinearGradient(colors: [Palette.tileTop, Palette.tileBottom],
                                      startPoint: .top, endPoint: .bottom))
        }
    }
}

struct PadView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PadEntry

    var body: some View {
        let compact = family == .systemSmall
        let gap: CGFloat = compact ? 6 : 8
        let n = entry.names + Array(repeating: "", count: max(0, 4 - entry.names.count))
        VStack(spacing: gap) {
            HStack(spacing: gap) { Tile(name: n[0], compact: compact); Tile(name: n[1], compact: compact) }
            HStack(spacing: gap) { Tile(name: n[2], compact: compact); Tile(name: n[3], compact: compact) }
        }
        .containerBackground(for: .widget) { Palette.background }
    }
}

// MARK: - Widget

struct ShortcutPadWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "ShortcutPad", intent: PadConfigIntent.self, provider: PadProvider()) { entry in
            PadView(entry: entry)
        }
        .configurationDisplayName("Shortcut Pad")
        .description("4 shortcut trong một ô 2×2.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct ShortcutPadBundle: WidgetBundle {
    var body: some Widget { ShortcutPadWidget() }
}
