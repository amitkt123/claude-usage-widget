import Foundation
import UsageCore

/// Holds the limits of the account Claude Code is logged in with. Watches the
/// data folder (the feed script replaces limits.json with an atomic `mv`, which
/// changes the folder, not the old file) and re-reads every 5 s, which also
/// picks up a /login to another account and keeps countdowns and staleness current.
@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var account: ClaudeAccount?
    @Published private(set) var snapshot: LimitsSnapshot?
    @Published private(set) var now = Date()

    private let fileURL: URL
    private let accountURL: URL
    private var limits = LimitsFile(accounts: [:])
    private var accountFileDate: Date?
    private var watcher: DispatchSourceFileSystemObject?
    private var timer: Timer?

    init(directory: URL, accountFile: URL) {
        fileURL = directory.appendingPathComponent("limits.json")
        accountURL = accountFile
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        reload()
        watch(directory)
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    /// Re-reads the logged-in account and limits.json. A missing, empty or
    /// malformed limits.json keeps the last good one.
    func reload() {
        now = Date()
        reloadAccount()
        if let data = try? Data(contentsOf: fileURL), let decoded = try? SnapshotDecoder.decode(data) {
            limits = decoded
        }
        let current = limits.snapshot(for: account?.id)
        if current != snapshot { snapshot = current }
    }

    /// `.claude.json` is large and Claude Code rewrites it often, so it is parsed
    /// only when its modification date changes. A read caught mid-write keeps the
    /// last known account and is retried on the next tick.
    private func reloadAccount() {
        let attributes = try? FileManager.default.attributesOfItem(atPath: accountURL.path)
        let modified = attributes?[.modificationDate] as? Date
        guard modified != accountFileDate else { return }
        let decoded: ClaudeAccount?
        if modified == nil {
            decoded = nil // no file: not logged in
        } else {
            do {
                decoded = try AccountDecoder.decode(Data(contentsOf: accountURL))
            } catch {
                return
            }
        }
        accountFileDate = modified
        if decoded != account { account = decoded }
    }

    private func watch(_ directory: URL) {
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcher = source
    }
}
