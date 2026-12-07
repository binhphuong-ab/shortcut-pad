import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Configuration (right-click widget → Edit "Shortcut Pad")

/// A tile's shortcut, stored BY ID. The edit sheet asks `ShortcutQuery` for
/// the current name of each stored ID, so a renamed shortcut shows its new
/// name and a deleted one shows nothing.
struct ShortcutEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Shortcut"
    static let defaultQuery = ShortcutQuery()

    /// Picker entry meaning "leave this tile empty".
    static let empty = ShortcutEntity(id: "none", name: "— Trống —")

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ShortcutQuery: EntityQuery {
    /// Resolves stored IDs; IDs that no longer exist are simply not returned.
    func entities(for identifiers: [String]) async throws -> [ShortcutEntity] {
        let all = Dictionary(uniqueKeysWithValues: ShortcutStore.pickerEntities().map { ($0.id, $0) })
        return identifiers.compactMap { all[$0] }
    }

    /// The picker: "— Trống —" first, then the shortcuts that exist now.
    func suggestedEntities() async throws -> [ShortcutEntity] {
        ShortcutStore.pickerEntities()
    }
}

struct PadConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Shortcut Pad"
    static let description = IntentDescription("Chọn shortcut cho từng ô. Ô không chọn sẽ để trống.")

    // No defaults: a tile shows something only if you picked it.
    @Parameter(title: "Ô 1") var slot1: ShortcutEntity?
    @Parameter(title: "Ô 2") var slot2: ShortcutEntity?
    @Parameter(title: "Ô 3") var slot3: ShortcutEntity?
    @Parameter(title: "Ô 4") var slot4: ShortcutEntity?

    var slotIDs: [String?] { [slot1, slot2, slot3, slot4].map { $0?.id } }
}

enum ShortcutStore {
    /// Published by the host app into this extension's container; nil if never published.
    static func load() -> [ShortcutInfo]? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              let data = try? Data(contentsOf: base.appendingPathComponent("ShortcutPad/shortcuts.json"))
        else { return nil }
        return try? JSONDecoder().decode([ShortcutInfo].self, from: data)
    }

    static func pickerEntities() -> [ShortcutEntity] {
        [ShortcutEntity.empty] + (load() ?? []).map { ShortcutEntity(id: $0.id, name: $0.name) }
    }

    /// What each tile shows: the shortcut with that ID under its CURRENT name,
    /// or nil (empty tile) if unpicked, "— Trống —", or deleted.
    static func tiles(for ids: [String?]) -> [ShortcutInfo?] {
        let byID = Dictionary(uniqueKeysWithValues: (load() ?? []).map { ($0.id, $0) })
        return ids.map { id in
            guard let id, id != ShortcutEntity.empty.id else { return nil }
            return byID[id]
        }
    }
}

// MARK: - Timeline

struct PadEntry: TimelineEntry {
    let date: Date
    let tiles: [ShortcutInfo?]
}

struct PadProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PadEntry {
        PadEntry(date: .now, tiles: [nil, nil, nil, nil])
    }

    func snapshot(for configuration: PadConfigIntent, in context: Context) async -> PadEntry {
        if context.isPreview {
            // Widget gallery: show your first shortcuts so the preview isn't blank.
            let first: [ShortcutInfo?] = Array((ShortcutStore.load() ?? []).prefix(4))
            return PadEntry(date: .now, tiles: first + Array(repeating: nil, count: 4 - first.count))
        }
        return entry(configuration)
    }

    func timeline(for configuration: PadConfigIntent, in context: Context) async -> Timeline<PadEntry> {
        // The host app reloads us whenever the shortcut list changes; the
        // periodic refresh is only a safety net.
        Timeline(entries: [entry(configuration)], policy: .after(.now.addingTimeInterval(15 * 60)))
    }

    private func entry(_ configuration: PadConfigIntent) -> PadEntry {
        PadEntry(date: .now, tiles: ShortcutStore.tiles(for: configuration.slotIDs))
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
    let shortcut: ShortcutInfo?
    let compact: Bool

    /// .fullColor on the active desktop; .accented when another app is in
    /// front (seen in logs on macOS 27). Accented mode flattens each group of
    /// content to ONE solid tint and ignores opacity, so a filled tile and the
    /// text on it become the same colour. There: outline only, no fill;
    /// the icon goes to the accent group.
    @Environment(\.widgetRenderingMode) private var mode
    private var vibrant: Bool { mode != .fullColor }

    var body: some View {
        if let shortcut {
            button(shortcut)
        } else if vibrant {
            Color.clear
        } else {
            RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous)
                .fill(Palette.empty)
        }
    }

    private func button(_ shortcut: ShortcutInfo) -> some View {
        let name = shortcut.name
        return Button(intent: RunShortcutIntent(id: shortcut.id, name: name)) {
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
        let t = entry.tiles + Array(repeating: nil, count: max(0, 4 - entry.tiles.count))
        VStack(spacing: gap) {
            HStack(spacing: gap) { Tile(shortcut: t[0], compact: compact); Tile(shortcut: t[1], compact: compact) }
            HStack(spacing: gap) { Tile(shortcut: t[2], compact: compact); Tile(shortcut: t[3], compact: compact) }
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
        .description("4 shortcut trong một ô 2×2. Ô không chọn sẽ để trống.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct ShortcutPadBundle: WidgetBundle {
    var body: some Widget { ShortcutPadWidget() }
}
