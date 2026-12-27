import Foundation
import LogoSwitch
import os

/// Reads the usage of one session from its transcript, off the main actor.
///
/// Many sessions share the config dir of an account, and every answer in one of them makes all
/// look (#152). So this remembers where the transcript is and reads it again only when it
/// changed. Read-only over claude's own transcripts — never credentials / keychain (#34).
actor TranscriptReader {

    private struct Content {
        let sessionId: String
        let url: URL
        var size: Int?
        var date: Date?
        var usage: ClaudeUsageReader.Usage?
        var cost: ClaudeUsageReader.SessionCost?
    }

    private static let log = Logger(subsystem: "app.getlogos.logos", category: "window-usage")

    /// Looking through all folders takes a third of a second in a config dir with 20,000 of them,
    /// and the dir changes many times a minute.
    private static let timeBetweenScans = Duration.seconds(60)

    private let statusFile: String?
    private let conversationFile: String?
    private let folderName: String?
    private let now: @Sendable () -> ContinuousClock.Instant
    private let onScan: @Sendable () -> Void
    private var content: Content?
    private var retryAfter: Duration?
    private var lastScan: (sessionId: String, time: ContinuousClock.Instant)?

    /// - Parameters:
    ///   - statusFile: Where the session reports its context window.
    ///   - conversationFile: Where it reports its conversation, and the path of the transcript.
    ///   - folder: Where `claude` works, which tells where its transcript is without a report.
    init(
        statusFile: String?, conversationFile: String? = nil, folder: String?,
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now },
        onScan: @escaping @Sendable () -> Void = {}
    ) {
        self.statusFile = statusFile
        self.conversationFile = conversationFile
        folderName = folder.map(ClaudeUsageReader.transcriptFolderName(of:))
        self.now = now
        self.onScan = onScan
    }

    /// `nil` when nothing is known about the session yet.
    func read(configDir: String, sessionId: String?) -> SessionUsageModel.Snapshot? {
        let window = statusFile.flatMap {
            StatusLineChannel.reportedContextWindow(inFile: $0, conversation: sessionId)
        }
        guard let sessionId else {
            return window.map { .init(contextTokens: 0, contextMax: $0, hasAnswer: false, isWritten: false) }
        }
        retryAfter = nil
        if content?.sessionId != sessionId {
            content = find(sessionId, in: configDir).map { Content(sessionId: sessionId, url: $0) }
        }
        let hadContent = content != nil
        update()
        if hadContent, content == nil {
            // This change can be the last one for a while.
            content = find(sessionId, in: configDir).map { Content(sessionId: sessionId, url: $0) }
            update()
        }
        guard let content, let usage = content.usage, let cost = content.cost else {
            // The size of the window is known before the first answer.
            return window == nil && retryAfter == nil && content == nil ? nil
                : SessionUsageModel.Snapshot(
                    contextTokens: 0, contextMax: window, hasAnswer: false, isWritten: (content?.size ?? 0) > 0,
                    retryAfter: retryAfter)
        }
        return SessionUsageModel.Snapshot(
            contextTokens: usage.contextTokens,
            // #95: derive the window from the model, not a hardcoded default. The transcript's
            // `usage.model` gives the family; the account's settings.json carries the `[1m]`
            // beta the transcript omits.
            contextMax: ClaudeUsageReader.contextWindow(
                sessionModel: usage.model,
                selectedModel: ClaudeUsageReader.selectedModel(inConfigDir: configDir),
                observedTokens: usage.contextTokens,
                // #113: what the session itself reported, when the channel is installed for this
                // account. nil for the system-default account, where Logos does not write.
                reportedWindow: window),
            sessionCostUSD: cost.usd,
            hasUnpricedModel: cost.hasUnpricedModel,
            modelID: usage.model,
            effort: usage.effort,
            cliVersion: usage.version,
            gitBranch: usage.gitBranch)
    }

    private func find(_ sessionId: String, in configDir: String) -> URL? {
        let report = conversationFile.flatMap(ConversationReports.report(inFile:))
        var isReported = false
        if let report, report.conversation == sessionId, let path = report.transcript,
           (path as NSString).lastPathComponent == "\(sessionId).jsonl",
           RealPath.of(path).hasPrefix(RealPath.of(configDir) + "/") {
            if FileManager.default.fileExists(atPath: path) { return URL(fileURLWithPath: path) }
            // It is made with the first message, which the watcher sees. So one look through all
            // folders is enough, for one that was moved.
            isReported = true
        }
        if let folderName {
            let expected = URL(fileURLWithPath: configDir)
                .appending(components: "projects", folderName, "\(sessionId).jsonl")
            if FileManager.default.fileExists(atPath: expected.path) { return expected }
        }
        // `claude` can work in another folder, and shortens a long name.
        if let lastScan, lastScan.sessionId == sessionId,
           now() - lastScan.time < Self.timeBetweenScans {
            retryAfter = Self.timeBetweenScans - (now() - lastScan.time)
            return nil
        }
        lastScan = (sessionId, now())
        onScan()
        let found = ClaudeUsageReader.sessionTranscriptURL(inConfigDir: configDir, sessionId: sessionId)
        if found == nil, !isReported { retryAfter = Self.timeBetweenScans }
        return found
    }

    /// Keeps what was read before when the file cannot be read now.
    private func update() {
        guard var content else { return }
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: content.url.path)
            let size = attributes[.size] as? Int, date = attributes[.modificationDate] as? Date
            guard content.size != size || content.date != date else { return }
            let text = try String(contentsOf: content.url, encoding: .utf8)
            content.size = size
            content.date = date
            // #48: context is the latest turn's occupancy, cost is every turn of the same text.
            content.usage = ClaudeUsageReader.parse(transcriptContents: text)
            content.cost = ClaudeUsageReader.sessionCost(transcriptContents: text)
            self.content = content
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // It was moved or deleted.
            self.content = nil
        } catch {
            // #83: a real fault must leave a trail. The path can carry an account identifier, and
            // `localizedDescription` embeds the file name, so it is `.private` (#22 / #34).
            Self.log.error("transcript read failed: \(error.localizedDescription, privacy: .private)")
        }
    }
}
