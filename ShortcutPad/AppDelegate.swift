import AppKit
import WidgetKit

/// Background helper for the Shortcut Pad widget.
///
/// The widget is sandboxed and cannot launch processes, so each tile opens
/// `shortcutpad://run?name=<shortcut>`. macOS hands that URL to this app,
/// which runs `/usr/bin/shortcuts run <name>` and quits. No window, no Dock icon
/// (LSUIElement).
///
/// URLs:
///   shortcutpad://run?name=Sleep   run a shortcut
///   shortcutpad://refresh          only refresh the widget's shortcut list
@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var handledURL = false

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // If the system launches us to perform RunShortcutIntent, report
        // errors and quit when done (no welcome dialog).
        ShortcutRunner.onAppRun = { [weak self] name, result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.handledURL = true
                self.report(name, result)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { NSApp.terminate(nil) }
            }
        }
        ShortcutCatalog.publishToWidget()

        // Opened by hand (Finder/Spotlight) rather than by a widget tap:
        // explain where the widget lives, then quit.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self, !self.handledURL else { return }
            self.showWelcome()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        handledURL = true
        for url in urls { handle(url) }
        NSApp.terminate(nil)
    }

    private func handle(_ url: URL) {
        guard url.scheme == "shortcutpad" else { return }
        switch url.host {
        case "run":
            let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "name" })?.value ?? ""
            guard !name.isEmpty else { return }
            run(shortcut: name)
        case "refresh":
            break // publishToWidget() already ran at launch
        default:
            break
        }
    }

    private func run(shortcut name: String) {
        report(name, ShortcutRunner.run(name))
    }

    private func report(_ name: String, _ result: (status: Int32, stderr: String)) {
        guard result.status != 0 else { return }
        alert("Shortcut “\(name)” bị lỗi",
              result.stderr.isEmpty
                ? "Mã lỗi \(result.status). Kiểm tra tên shortcut trong widget."
                : result.stderr)
    }

    private func showWelcome() {
        alert("Shortcut Pad đang sẵn sàng",
              "Thêm widget: chuột phải desktop → Edit Widgets… → tìm “Shortcut Pad”.\n"
            + "Đổi shortcut từng ô: chuột phải widget → Edit “Shortcut Pad”.")
        NSApp.terminate(nil)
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
/// (its own container), so the widget's edit sheet can offer a picker.
enum ShortcutCatalog {
    static let widgetBundleID = "com.binhphuongab.ShortcutPad.Widget"

    static func publishToWidget() {
        let names = listShortcuts()
        guard !names.isEmpty else { return }

        let container = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/\(widgetBundleID)/Data")
        // Only write into a container the system has already created.
        guard FileManager.default.fileExists(atPath: container.path) else { return }

        let dir = container.appendingPathComponent("Library/Application Support/ShortcutPad")
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(names)
            try data.write(to: dir.appendingPathComponent("shortcuts.json"), options: .atomic)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            NSLog("ShortcutPad: could not publish list: \(error)")
        }
    }

    static func listShortcuts() -> [String] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        task.arguments = ["list"]
        let out = Pipe()
        task.standardOutput = out
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return (String(data: data, encoding: .utf8) ?? "")
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
