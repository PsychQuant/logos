import Foundation
import CoreServices

@MainActor
public final class FileWatcher {

    private let watchPath: String
    private let debounce: TimeInterval
    private let maximumDelay: TimeInterval?
    private let callback: () -> Void

    private var stream: FSEventStreamRef?
    private var debounceTimer: DispatchSourceTimer?
    /// When the first change came that was not reported yet.
    private var firstUnreported: DispatchTime?
    private let queue = DispatchQueue(label: "app.getlogos.logos.filewatcher")

    /// - Parameters:
    ///   - debounce: How long nothing must change before a change is reported.
    ///   - maximumDelay: When a change is reported even if others keep coming. Without it, a
    ///     folder that never rests is never reported.
    public init(
        path: String, debounce: TimeInterval = 0.5, maximumDelay: TimeInterval? = nil,
        callback: @escaping () -> Void
    ) {
        self.watchPath = path
        self.debounce = debounce
        self.maximumDelay = maximumDelay
        self.callback = callback
    }

    public func start() {
        let parentDir = (watchPath as NSString).deletingLastPathComponent
        let pathsToWatch: CFArray = [parentDir] as CFArray

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let callbackC: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let me = Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue()
            DispatchQueue.main.async {
                // It can have been stopped while this waited.
                guard me.stream != nil else { return }
                me.handleFSEvent()
            }
        }

        stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callbackC,
            &context,
            pathsToWatch,
            UInt64(kFSEventStreamEventIdSinceNow),
            0.1,
            UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer)
        )
        guard let s = stream else { return }
        FSEventStreamSetDispatchQueue(s, queue)
        FSEventStreamStart(s)
    }

    public func stop() {
        if let s = stream {
            FSEventStreamStop(s)
            FSEventStreamInvalidate(s)
            FSEventStreamRelease(s)
            stream = nil
        }
        debounceTimer?.cancel()
        debounceTimer = nil
        firstUnreported = nil
    }

    private func report() {
        debounceTimer?.cancel()
        debounceTimer = nil
        firstUnreported = nil
        callback()
    }

    /// Not private for tests, which cannot time real changes.
    func handleFSEvent() {
        let first = firstUnreported ?? .now()
        // The timer can be due already but wait behind more changes.
        if let maximumDelay, .now() >= first + maximumDelay, firstUnreported != nil { return report() }
        firstUnreported = first
        var deadline = DispatchTime.now() + debounce
        if let maximumDelay { deadline = min(deadline, first + maximumDelay) }
        debounceTimer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue.main)
        t.schedule(deadline: deadline)
        t.setEventHandler { [weak self] in self?.report() }
        t.resume()
        debounceTimer = t
    }

    /// #91: self-cleaning backstop. The FSEventStream holds `passUnretained(self)`, so a running
    /// stream on a deallocated watcher derefs freed memory on the next event (use-after-free).
    /// A plain nonisolated `deinit` can't touch the non-Sendable `FSEventStreamRef`, but
    /// `isolated deinit` (SE-0371, Swift 6.1+) runs on this `@MainActor` type's actor, so `stop()`
    /// — which invalidates + releases the stream — is reachable. `stop()` is idempotent, so an
    /// owner that already called it on unbind/teardown (`PDFLivePreviewModel.unbind`,
    /// `SessionUsageModel`) is unaffected; this guarantees cleanup even when they don't.
    isolated deinit {
        stop()
    }
}
