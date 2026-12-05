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

/// Claude Code's own config, which names the logged-in account.
let accountFile: URL = {
    if let override = ProcessInfo.processInfo.environment["CLAUDE_USAGE_WIDGET_ACCOUNT_FILE"], !override.isEmpty {
        return URL(fileURLWithPath: override)
    }
    return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude.json")
}()

let store = UsageStore(directory: dataDirectory, accountFile: accountFile)
let controller = EdgePanelController(store: store)
controller.show()
app.run()
