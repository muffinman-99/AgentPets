import Foundation

final class AIHubReader {
    private let hubURL: URL

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.hubURL = home.appendingPathComponent("AI_Hub", isDirectory: true)
    }

    /// Optional integration: silently returns empty if ~/AI_Hub does not exist.
    func readAll() -> [String: AIHubAgentInfo] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: hubURL.path) else { return [:] }

        var map: [String: AIHubAgentInfo] = [:]

        let claimedDir = hubURL.appendingPathComponent("tasks/claimed", isDirectory: true)
        if let files = try? fm.contentsOfDirectory(at: claimedDir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) {
            for file in files where file.pathExtension == "md" {
                let name = file.deletingPathExtension().lastPathComponent
                let parts = name.components(separatedBy: "__")
                guard parts.count >= 2 else { continue }
                let key = parts[0].lowercased()
                let taskSlug = parts.dropFirst().joined(separator: "__")
                let attrs = try? file.resourceValues(forKeys: [.contentModificationDateKey])
                let modDate = attrs?.contentModificationDate ?? Date()

                var title = taskSlug
                if let content = try? String(contentsOf: file, encoding: .utf8) {
                    if let heading = content.components(separatedBy: .newlines).first(where: { $0.hasPrefix("# ") }) {
                        title = String(heading.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                    }
                }

                let isExpired = Date().timeIntervalSince(modDate) > 2 * 3600
                var info = map[key] ?? AIHubAgentInfo()
                info.claimedTaskTitle = title
                info.claimedTaskPath = file.path
                info.claimedAt = modDate
                info.isClaimExpired = isExpired
                map[key] = info
            }
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        let logDir = hubURL.appendingPathComponent("log", isDirectory: true)

        for key in ["claude", "codex", "gemini", "muse", "cursor", "windsurf", "opencode", "aider"] {
            let logFile = logDir.appendingPathComponent("\(key)-\(today).md")
            if let content = try? String(contentsOf: logFile, encoding: .utf8) {
                let lines = content
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if let last = lines.last {
                    var info = map[key] ?? AIHubAgentInfo()
                    info.latestLogLine = last
                    map[key] = info
                }
            }
        }

        return map
    }
}
