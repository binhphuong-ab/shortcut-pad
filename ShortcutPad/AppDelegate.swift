import AppKit
import ServiceManagement
import WidgetKit

/// Background helper for the Shortcut Pad widget. No window, no Dock icon
/// (LSUIElement); stays running and starts at login.
///
/// - The widget is sandboxed and cannot launch processes, so a tile tap
///   (RunShortcutIntent) either runs here directly or reaches us through
///   `shortcutpad://run?name=<shortcut>`; we run `/usr/bin/shortcuts run`.
/// - Every few seconds we read `shortcuts list --show-identifiers` (≈10 ms) and, when it changed,
///   publish it into the widget's container and reload the widget, so deleted
///   or renamed shortcuts disappear from the tiles and the edit-sheet picker.
///
/// URLs:
///   shortcutpad://run?id=<UUID>&name=Sleep   run a shortcut (id preferred)
///   shortcutpad://refresh          republish the shortcut list now
@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var watchTimer: Timer?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Taps the system routes to RunShortcutIntent in this process.
        ShortcutRunner.onAppRun = { [weak self] name, result in
            DispatchQueue.main.async { self?.report(name, result) }
        }

        registerLoginItem()

        ShortcutCatalog.publishIfChanged(force: true)
        watchTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in
            ShortcutCatalog.publishIfChanged()
        }
        watchTimer?.tolerance = 1
    }

    /// Opened again by hand (Finder/Spotlight) while already running.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        alert("Shortcut Pad đang chạy nền",
              "Thêm widget: chuột phải desktop → Edit Widgets… → tìm “Shortcut Pad”.\n"
            + "Đổi shortcut từng ô: chuột phải widget → Edit “Shortcut Pad”.")
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { handle(url) }
    }

    private func handle(_ url: URL) {
        guard url.scheme == "shortcutpad" else { return }
        switch url.host {
        case "run":
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let id = items.first(where: { $0.name == "id" })?.value ?? ""
            let name = items.first(where: { $0.name == "name" })?.value ?? ""
            let target = id.isEmpty ? name : id      // `shortcuts run` takes either
            guard !target.isEmpty else { return }
            // Off the main thread: `shortcuts run` blocks until the shortcut ends.
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let result = ShortcutRunner.run(target)
                DispatchQueue.main.async { self?.report(name, result) }
            }
        case "refresh":
            ShortcutCatalog.publishIfChanged(force: true)
        default:
            break
        }
    }

    private func registerLoginItem() {
        let service = SMAppService.mainApp
        guard service.status != .enabled else { return }
        do {
            try service.register()
        } catch {
            NSLog("ShortcutPad: login item registration failed: \(error)")
        }
    }

    private func report(_ name: String, _ result: (status: Int32, stderr: String)) {
        guard result.status != 0 else { return }
        alert("Shortcut “\(name)” bị lỗi",
              result.stderr.isEmpty
                ? "Mã lỗi \(result.status). Kiểm tra tên shortcut trong widget."
                : result.stderr)
    }

    private func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}

/// Writes the user's shortcut names where the sandboxed widget can read them
/// (its own container).
enum ShortcutCatalog {
    static let widgetBundleID = "com.binhphuongab.ShortcutPad.Widget"
    private static var lastPublished: [ShortcutInfo]?

    static func publishIfChanged(force: Bool = false) {
        guard let names = listShortcuts() else { return }   // command failed: keep old list
        guard force || names != lastPublished else { return }

        let container = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/\(widgetBundleID)/Data")
        // Only write into a container the system has already created
        // (it appears once the widget has been shown).
        guard FileManager.default.fileExists(atPath: container.path) else { return }

        let dir = container.appendingPathComponent("Library/Application Support/ShortcutPad")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try JSONEncoder().encode(names)
                .write(to: dir.appendingPathComponent("shortcuts.json"), options: .atomic)
            lastPublished = names
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            NSLog("ShortcutPad: could not publish list: \(error)")
        }
    }

    /// nil when the command itself fails (so a glitch never blanks the widget).
    /// Lines look like `Close Finder & Preview (E8ACB054-2A55-…)`.
    static func listShortcuts() -> [ShortcutInfo]? {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        task.arguments = ["list", "--show-identifiers"]
        let out = Pipe()
        task.standardOutput = out
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { return nil }
        return (String(data: data, encoding: .utf8) ?? "")
            .split(separator: "\n")
            .compactMap { parse(String($0)) }
    }

    /// Splits `Name (ID)` on the LAST " (" so names containing parentheses work.
    static func parse(_ line: String) -> ShortcutInfo? {
        let line = line.trimmingCharacters(in: .whitespaces)
        guard line.hasSuffix(")"), let open = line.range(of: " (", options: .backwards) else { return nil }
        let name = String(line[..<open.lowerBound])
        let id = String(line[open.upperBound..<line.index(before: line.endIndex)])
        guard !name.isEmpty, !id.isEmpty else { return nil }
        return ShortcutInfo(id: id, name: name)
    }
}
