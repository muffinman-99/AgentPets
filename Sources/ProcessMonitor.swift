import AppKit
import Darwin
import Foundation

struct ProcessActivity {
    var isRunning: Bool = false
    var isBusy: Bool = false
    var detectedAppName: String?
    var pidCount: Int = 0
}

final class ProcessMonitor {
    private var lastCpuTimes: [pid_t: UInt64] = [:]
    private var lastSampleDate: Date = Date()

    static func detectInstalledAgents() -> Set<AgentID> {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        var found = Set<AgentID>()

        func appExists(_ name: String) -> Bool {
            fm.fileExists(atPath: "/Applications/\(name).app") ||
            fm.fileExists(atPath: "\(home)/Applications/\(name).app")
        }

        func anyPathExists(_ paths: [String]) -> Bool {
            paths.contains { fm.fileExists(atPath: $0) }
        }

        if appExists("Claude") { found.insert(.claudeApp) }
        if anyPathExists(["\(home)/.claude", "\(home)/.local/share/claude", "/usr/local/bin/claude", "/opt/homebrew/bin/claude"]) {
            found.insert(.claudeCli)
        }
        if anyPathExists(["\(home)/.codex", "/usr/local/bin/codex", "/opt/homebrew/bin/codex"]) || appExists("Codex") {
            found.insert(.codex)
        }
        if appExists("Antigravity") { found.insert(.agyApp) }
        if anyPathExists(["\(home)/.gemini/antigravity-cli", "/usr/local/bin/agy", "/opt/homebrew/bin/agy"]) {
            found.insert(.agyCli)
        }
        if anyPathExists(["/usr/local/bin/gemini", "/opt/homebrew/bin/gemini", "\(home)/.local/bin/gemini"]) {
            found.insert(.gemini)
        }
        if appExists("Muse") { found.insert(.muse) }
        if appExists("Cursor") { found.insert(.cursor) }
        if appExists("Windsurf") { found.insert(.windsurf) }
        if anyPathExists(["\(home)/.opencode", "/usr/local/bin/opencode", "/opt/homebrew/bin/opencode", "\(home)/.local/bin/opencode"]) {
            found.insert(.opencode)
        }
        if anyPathExists(["/usr/local/bin/aider", "/opt/homebrew/bin/aider", "\(home)/.local/bin/aider"]) {
            found.insert(.aider)
        }

        // Sensible fallback if nothing detected
        if found.isEmpty {
            found = [.claudeCli, .codex, .agyApp, .cursor]
        }
        return found
    }

    func sample() -> [AgentID: ProcessActivity] {
        var result: [AgentID: ProcessActivity] = [:]
        for agent in AgentID.allCases {
            result[agent] = ProcessActivity()
        }

        let now = Date()
        let dt = max(0.5, now.timeIntervalSince(lastSampleDate))
        var nextCpuTimes: [pid_t: UInt64] = [:]

        // 1. Running GUI apps
        for app in NSWorkspace.shared.runningApplications {
            let name = (app.localizedName ?? "").lowercased()
            let bundleId = (app.bundleIdentifier ?? "").lowercased()
            let pid = app.processIdentifier

            if name == "claude" || bundleId.contains("anthropic.claudefordesktop") {
                update(&result[.claudeApp]!, pid: pid, appName: app.localizedName ?? "Claude", dt: dt, nextCpuTimes: &nextCpuTimes)
            } else if name.contains("antigravity") || bundleId.contains("antigravity") {
                update(&result[.agyApp]!, pid: pid, appName: app.localizedName ?? "Antigravity", dt: dt, nextCpuTimes: &nextCpuTimes)
            } else if name == "muse" || bundleId == "com.meta.endo" {
                update(&result[.muse]!, pid: pid, appName: app.localizedName ?? "Muse", dt: dt, nextCpuTimes: &nextCpuTimes)
            } else if name == "codex" || bundleId.contains("openai.codex") {
                update(&result[.codex]!, pid: pid, appName: app.localizedName ?? "Codex", dt: dt, nextCpuTimes: &nextCpuTimes)
            } else if name == "cursor" || bundleId.contains("todesktop.230313mzl4w4u92") {
                update(&result[.cursor]!, pid: pid, appName: app.localizedName ?? "Cursor", dt: dt, nextCpuTimes: &nextCpuTimes)
            } else if name == "windsurf" || bundleId.contains("codeium.windsurf") {
                update(&result[.windsurf]!, pid: pid, appName: app.localizedName ?? "Windsurf", dt: dt, nextCpuTimes: &nextCpuTimes)
            }
        }

        // 2. Running user processes via libproc
        let bufferSize = proc_listallpids(nil, 0)
        if bufferSize > 0 {
            var pids = [pid_t](repeating: 0, count: Int(bufferSize) + 64)
            let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
            let myPid = getpid()

            if count > 0 {
                for i in 0..<Int(count) {
                    let pid = pids[i]
                    if pid <= 0 || pid == myPid { continue }
                    // Our own quota queries spawn claude/agy; they are not agent activity
                    if Self.isDescendant(pid, of: myPid) { continue }

                    var pathBuf = [CChar](repeating: 0, count: 4096)
                    let pathLen = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
                    guard pathLen > 0 else { continue }
                    let fullPath = String(cString: pathBuf)
                    let lowerPath = fullPath.lowercased()
                    let basename = URL(fileURLWithPath: fullPath).lastPathComponent.lowercased()

                    if lowerPath.contains("agentpets") || lowerPath.contains("agent-pets") || lowerPath.contains("agentdesk") {
                        continue
                    }

                    if lowerPath.contains("/claude.app/") {
                        update(&result[.claudeApp]!, pid: pid, appName: "Claude", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if basename == "claude" || lowerPath.contains("/.local/share/claude/") || lowerPath.contains("/.claude/") || lowerPath.contains("claude-code") {
                        update(&result[.claudeCli]!, pid: pid, appName: result[.claudeCli]?.detectedAppName ?? "Terminal", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if basename == "codex" || lowerPath.contains("/codex.app/") || lowerPath.contains("/@openai/codex") {
                        update(&result[.codex]!, pid: pid, appName: result[.codex]?.detectedAppName ?? "Terminal", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if lowerPath.contains("/antigravity.app/") {
                        update(&result[.agyApp]!, pid: pid, appName: "Antigravity", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if basename == "agy" || lowerPath.contains("antigravity-cli") {
                        update(&result[.agyCli]!, pid: pid, appName: result[.agyCli]?.detectedAppName ?? "Terminal", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if basename == "gemini" || lowerPath.contains("gemini-cli") {
                        update(&result[.gemini]!, pid: pid, appName: result[.gemini]?.detectedAppName ?? "Terminal", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if basename == "muse" || lowerPath.contains("/muse.app/") {
                        update(&result[.muse]!, pid: pid, appName: "Muse", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if lowerPath.contains("/cursor.app/") {
                        update(&result[.cursor]!, pid: pid, appName: "Cursor", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if lowerPath.contains("/windsurf.app/") {
                        update(&result[.windsurf]!, pid: pid, appName: "Windsurf", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if basename == "opencode" || lowerPath.contains("/.opencode/bin/") {
                        update(&result[.opencode]!, pid: pid, appName: result[.opencode]?.detectedAppName ?? "Terminal", dt: dt, nextCpuTimes: &nextCpuTimes)
                    } else if basename == "aider" || lowerPath.contains("/aider-chat/") {
                        update(&result[.aider]!, pid: pid, appName: result[.aider]?.detectedAppName ?? "Terminal", dt: dt, nextCpuTimes: &nextCpuTimes)
                    }
                }
            }
        }

        lastCpuTimes = nextCpuTimes
        lastSampleDate = now
        return result
    }

    /// Whether `ancestor` has spawned any process (at any depth) since `time`.
    /// Returns true when `ancestor` is gone, so callers never guess from missing data.
    static func hasSpawned(_ ancestor: pid_t, since time: TimeInterval) -> Bool {
        guard ancestor > 1, kill(ancestor, 0) == 0 else { return true }
        let capacity = proc_listallpids(nil, 0)
        guard capacity > 0 else { return true }
        var pids = [pid_t](repeating: 0, count: Int(capacity) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard count > 0 else { return true }
        for pid in pids.prefix(Int(count)) where pid > 0 {
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
                  TimeInterval(info.pbi_start_tvsec) >= time.rounded(.down) else { continue }
            if isDescendant(pid, of: ancestor) { return true }
        }
        return false
    }

    private static func isDescendant(_ pid: pid_t, of ancestor: pid_t) -> Bool {
        var current = pid
        for _ in 0..<8 {
            var info = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
            guard proc_pidinfo(current, PROC_PIDTBSDINFO, 0, &info, size) == size else { return false }
            let parent = pid_t(info.pbi_ppid)
            if parent == ancestor { return true }
            if parent <= 1 { return false }
            current = parent
        }
        return false
    }

    /// proc_taskinfo reports Mach time units, which are not nanoseconds on Apple Silicon.
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    private func update(
        _ activity: inout ProcessActivity,
        pid: pid_t,
        appName: String,
        dt: TimeInterval,
        nextCpuTimes: inout [pid_t: UInt64]
    ) {
        activity.isRunning = true
        activity.pidCount += 1
        if activity.detectedAppName == nil {
            activity.detectedAppName = appName
        }

        if let cpuNs = readCpuTimeNs(pid: pid) {
            nextCpuTimes[pid] = cpuNs
            if let prev = lastCpuTimes[pid], cpuNs >= prev {
                let deltaSec = Double(cpuNs - prev) / 1_000_000_000.0
                let cpuUsage = deltaSec / dt
                if cpuUsage > 0.06 {
                    activity.isBusy = true
                }
            }
        }
    }

    private func readCpuTimeNs(pid: pid_t) -> UInt64? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.stride)
        let ret = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size)
        guard ret == size else { return nil }
        return (info.pti_total_user + info.pti_total_system) * UInt64(Self.timebase.numer) / UInt64(Self.timebase.denom)
    }
}
