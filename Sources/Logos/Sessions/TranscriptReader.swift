import Foundation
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

    private let statusFile: String?
    private var content: Content?

    init(statusFile: String?) {
        self.statusFile = statusFile
    }

    /// `nil` when there is no transcript or no answer in it yet.
    func read(configDir: String, sessionId: String?) -> SessionUsageModel.Snapshot? {
        guard let sessionId else { return nil }
        if content?.sessionId != sessionId {
            guard let url = ClaudeUsageReader.sessionTranscriptURL(
                inConfigDir: configDir, sessionId: sessionId)
            else { return nil }
            content = Content(sessionId: sessionId, url: url)
        }
        update()
        guard let content, let usage = content.usage, let cost = content.cost else { return nil }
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
                reportedWindow: statusFile.flatMap(StatusLineChannel.reportedContextWindow(inFile:))),
            sessionCostUSD: cost.usd,
            hasUnpricedModel: cost.hasUnpricedModel,
            modelID: usage.model,
            effort: usage.effort,
            cliVersion: usage.version,
            gitBranch: usage.gitBranch)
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
            // It was moved or deleted; look for it again next time.
            self.content = nil
        } catch {
            // #83: a real fault must leave a trail. The path can carry an account identifier, and
            // `localizedDescription` embeds the file name, so it is `.private` (#22 / #34).
            Self.log.error("transcript read failed: \(error.localizedDescription, privacy: .private)")
        }
    }
}
