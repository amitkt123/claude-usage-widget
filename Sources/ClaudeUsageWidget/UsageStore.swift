import Foundation
import UsageCore

/// Holds the latest limits snapshot. Watches the data folder (the feed script
/// replaces limits.json with an atomic `mv`, which changes the folder, not the
/// old file) and re-reads every 30 s so countdowns and staleness stay current.
@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshot: LimitsSnapshot?
    @Published private(set) var now = Date()

    private let fileURL: URL
    private var watcher: DispatchSourceFileSystemObject?
    private var timer: Timer?

    init(directory: URL) {
        fileURL = directory.appendingPathComponent("limits.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        reload()
        watch(directory)
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    /// Re-reads limits.json. A missing, empty or malformed file keeps the last good snapshot.
    func reload() {
        now = Date()
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? SnapshotDecoder.decode(data)
        else { return }
        if decoded != snapshot { snapshot = decoded }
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
