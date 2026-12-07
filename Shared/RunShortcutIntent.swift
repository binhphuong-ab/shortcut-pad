import AppIntents
import AppKit
import Foundation
import os

/// One shortcut as published by the helper app (`shortcuts list --show-identifiers`).
/// The widget stores tiles by `id`, so renames keep working and deleted
/// shortcuts can be recognised.
struct ShortcutInfo: Codable, Hashable {
    let id: String
    let name: String
}

/// The action behind each widget tile.
///
/// Compiled into BOTH the app and the widget: the system looks up an
/// interactive widget's intent metadata in the containing app's bundle, so an
/// intent that only exists in the extension (or a system one like
/// OpenURLIntent) is silently dropped.
struct RunShortcutIntent: AppIntent {
    static let title: LocalizedStringResource = "Run Shortcut"
    static let description = IntentDescription("Chạy một shortcut theo ID.")
    static let isDiscoverable = false

    @Parameter(title: "Shortcut ID")
    var shortcutID: String

    /// For error messages only.
    @Parameter(title: "Name")
    var name: String

    init() {}
    init(id: String, name: String) {
        self.shortcutID = id
        self.name = name
    }

    func perform() async throws -> some IntentResult {
        ShortcutRunner.request(id: shortcutID, name: name)
        return .result()
    }
}

enum ShortcutRunner {
    static let log = Logger(subsystem: "com.binhphuongab.ShortcutPad", category: "run")

    static var isExtension: Bool { Bundle.main.bundlePath.hasSuffix(".appex") }

    /// Called from the intent. In the sandboxed widget we cannot spawn
    /// processes, so hand off to the helper app via its URL scheme; in the
    /// helper app itself, run directly.
    static func request(id: String, name: String) {
        log.info("request \(name, privacy: .public) [\(id, privacy: .public)] from \(isExtension ? "widget" : "app", privacy: .public)")
        if isExtension {
            NSWorkspace.shared.open(runURL(id: id, name: name))
        } else {
            let result = run(id)
            onAppRun?(name, result)
        }
    }

    /// Set by the app to show errors.
    nonisolated(unsafe) static var onAppRun: ((String, (status: Int32, stderr: String)) -> Void)?

    static func runURL(id: String, name: String) -> URL {
        var c = URLComponents()
        c.scheme = "shortcutpad"
        c.host = "run"
        c.queryItems = [URLQueryItem(name: "id", value: id), URLQueryItem(name: "name", value: name)]
        return c.url!
    }

    /// Runs `/usr/bin/shortcuts run <id-or-name>` (helper app only).
    @discardableResult
    static func run(_ target: String) -> (status: Int32, stderr: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        task.arguments = ["run", target]
        let errPipe = Pipe()
        task.standardError = errPipe
        task.standardOutput = FileHandle.nullDevice
        do {
            try task.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let err = errPipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        log.info("ran \(target, privacy: .public) status \(task.terminationStatus)")
        return (task.terminationStatus, String(data: err, encoding: .utf8) ?? "")
    }
}
