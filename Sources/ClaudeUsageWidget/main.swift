import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let dataDirectory: URL = {
    if let override = ProcessInfo.processInfo.environment["CLAUDE_USAGE_WIDGET_DIR"], !override.isEmpty {
        return URL(fileURLWithPath: override, isDirectory: true)
    }
    return FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude/usage-widget", isDirectory: true)
}()

let store = UsageStore(directory: dataDirectory)
let controller = EdgePanelController(store: store)
controller.show()
app.run()
