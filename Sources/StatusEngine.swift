import AppKit
import Combine
import Foundation

@MainActor
final class StatusEngine: ObservableObject {
    @Published var snapshots: [AgentSnapshot] = []
    @Published var selectedAgent: AgentID? = nil
    @Published var hoveredAgent: AgentID? = nil
    @Published var animFrame: Int = 0
    @Published var customizations: [AgentID: PetCustomization] = [:] {
        didSet {
            saveCustomizations()
            onLayoutChanged?()
        }
    }
    @Published var sizePreset: PetSizePreset = .medium {
        didSet {
            UserDefaults.standard.set(sizePreset.rawValue, forKey: "AgentPets.sizePreset")
            onLayoutChanged?()
        }
    }
    @Published var windowMode: DeskWindowMode = .floating {
        didSet {
            UserDefaults.standard.set(windowMode.rawValue, forKey: "AgentPets.windowMode")
            onWindowModeChanged?(windowMode)
        }
    }
    @Published var backgroundStyle: DeskBackgroundStyle = .transparent {
        didSet {
            UserDefaults.standard.set(backgroundStyle.rawValue, forKey: "AgentPets.bgStyle")
        }
    }
    @Published var isMuted: Bool = false {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: "AgentPets.isMuted")
        }
    }
    @Published var stuckThresholdMinutes: Int = 3 {
        didSet {
            UserDefaults.standard.set(stuckThresholdMinutes, forKey: "AgentPets.stuckMinutes")
        }
    }
    @Published var hideOfflineAgents: Bool = false {
        didSet {
            UserDefaults.standard.set(hideOfflineAgents, forKey: "AgentPets.hideOffline")
            onLayoutChanged?()
        }
    }
    @Published var isDemoMode: Bool = false {
        didSet {
            refreshNow()
            onLayoutChanged?()
        }
    }

    var onStrongAlert: ((AgentSnapshot) -> Void)?
    var onGentleNotice: ((AgentSnapshot) -> Void)?
    var onWindowModeChanged: ((DeskWindowMode) -> Void)?
    var onSnapshotsUpdated: (([AgentSnapshot]) -> Void)?
    var onLayoutChanged: (() -> Void)?

    private let processMonitor = ProcessMonitor()
    private let hubReader = AIHubReader()
    private let statusDir: URL
    private let quotaDir: URL
    private let legacyStatusDir: URL
    private var pollTimer: Timer?
    private var animTimer: Timer?
    private var drawerAutoCloseTimer: Timer?

    var isDrawerHovered: Bool = false {
        didSet {
            if isDrawerHovered {
                drawerAutoCloseTimer?.invalidate()
            } else if selectedAgent != nil {
                scheduleDrawerAutoClose(seconds: 5.0)
            }
        }
    }

    private var stateStartDates: [AgentID: Date] = [:]
    private var previousStates: [AgentID: AgentWorkState] = [:]
    private var lastAlertDates: [AgentID: Date] = [:]
    private var acknowledgedUntil: [AgentID: Date] = [:]

    var enabledSnapshots: [AgentSnapshot] {
        let enabled = snapshots.filter { customization(for: $0.id).enabled }
        return enabled.isEmpty ? Array(snapshots.prefix(4)) : enabled
    }

    var visibleSnapshots: [AgentSnapshot] {
        let base = enabledSnapshots
        if !hideOfflineAgents || isDemoMode {
            return base
        }
        let active = base.filter { $0.state != .offline }
        return active.isEmpty ? base : active
    }

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.statusDir = home.appendingPathComponent(".local/share/agent-pets/status", isDirectory: true)
        self.quotaDir = home.appendingPathComponent(".local/share/agent-pets/quota", isDirectory: true)
        self.legacyStatusDir = home.appendingPathComponent(".local/share/agent-desk/status", isDirectory: true)
        try? FileManager.default.createDirectory(at: statusDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: quotaDir, withIntermediateDirectories: true)

        if let savedMode = UserDefaults.standard.string(forKey: "AgentPets.windowMode"),
           let mode = DeskWindowMode(rawValue: savedMode) {
            self.windowMode = mode
        }
        if let savedBg = UserDefaults.standard.string(forKey: "AgentPets.bgStyle"),
           let bg = DeskBackgroundStyle(rawValue: savedBg) {
            self.backgroundStyle = bg
        }
        if let savedSize = UserDefaults.standard.string(forKey: "AgentPets.sizePreset"),
           let preset = PetSizePreset(rawValue: savedSize) {
            self.sizePreset = preset
        }
        self.isMuted = UserDefaults.standard.bool(forKey: "AgentPets.isMuted")
        self.hideOfflineAgents = UserDefaults.standard.bool(forKey: "AgentPets.hideOffline")
        let savedStuck = UserDefaults.standard.integer(forKey: "AgentPets.stuckMinutes")
        if savedStuck > 0 {
            self.stuckThresholdMinutes = savedStuck
        }

        self.customizations = Self.loadCustomizations()

        let now = Date()
        for agent in AgentID.allCases {
            stateStartDates[agent] = now
            previousStates[agent] = .offline
        }

        refreshNow()
        startTimers()
    }

    func customization(for agent: AgentID) -> PetCustomization {
        customizations[agent] ?? PetCustomization(
            enabled: true,
            accessory: agent.defaultAccessory,
            colorTint: .original
        )
    }

    func updateCustomization(for agent: AgentID, _ mutate: (inout PetCustomization) -> Void) {
        var current = customization(for: agent)
        mutate(&current)
        customizations[agent] = current
    }

    func redetectInstalledAgents() {
        let detected = ProcessMonitor.detectInstalledAgents()
        var next = customizations
        for agent in AgentID.allCases {
            var c = next[agent] ?? PetCustomization(enabled: false, accessory: agent.defaultAccessory, colorTint: .original)
            c.enabled = detected.contains(agent)
            next[agent] = c
        }
        customizations = next
    }

    func resetAccessories() {
        var next = customizations
        for agent in AgentID.allCases {
            var c = next[agent] ?? PetCustomization(enabled: true, accessory: agent.defaultAccessory, colorTint: .original)
            c.accessory = agent.defaultAccessory
            c.colorTint = .original
            next[agent] = c
        }
        customizations = next
    }

    private static func loadCustomizations() -> [AgentID: PetCustomization] {
        if let data = UserDefaults.standard.data(forKey: "AgentPets.customizations"),
           let raw = try? JSONDecoder().decode([String: PetCustomization].self, from: data) {
            var map: [AgentID: PetCustomization] = [:]
            for agent in AgentID.allCases {
                map[agent] = raw[agent.rawValue] ?? PetCustomization(
                    enabled: false,
                    accessory: agent.defaultAccessory,
                    colorTint: .original
                )
            }
            return map
        }

        let detected = ProcessMonitor.detectInstalledAgents()
        var map: [AgentID: PetCustomization] = [:]
        for agent in AgentID.allCases {
            map[agent] = PetCustomization(
                enabled: detected.contains(agent),
                accessory: agent.defaultAccessory,
                colorTint: .original
            )
        }
        return map
    }

    private func saveCustomizations() {
        var raw: [String: PetCustomization] = [:]
        for (k, v) in customizations {
            raw[k.rawValue] = v
        }
        if let data = try? JSONEncoder().encode(raw) {
            UserDefaults.standard.set(data, forKey: "AgentPets.customizations")
        }
    }

    func selectAgent(_ agent: AgentID?, autoCloseSeconds: TimeInterval = 5.0) {
        selectedAgent = agent
        drawerAutoCloseTimer?.invalidate()
        if agent != nil && !isDrawerHovered {
            scheduleDrawerAutoClose(seconds: autoCloseSeconds)
        }
    }

    private func scheduleDrawerAutoClose(seconds: TimeInterval) {
        drawerAutoCloseTimer?.invalidate()
        drawerAutoCloseTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isDrawerHovered else { return }
                self.selectedAgent = nil
            }
        }
    }

    func startTimers() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }

        animTimer?.invalidate()
        animTimer = Timer.scheduledTimer(withTimeInterval: 0.24, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.animFrame = ((self?.animFrame ?? 0) + 1) % 240
            }
        }
    }

    func acknowledge(agent: AgentID) {
        acknowledgedUntil[agent] = Date().addingTimeInterval(180)
        for dir in [statusDir, legacyStatusDir] {
            let file = dir.appendingPathComponent("\(agent.rawValue).json")
            if let data = try? Data(contentsOf: file),
               var payload = try? JSONDecoder().decode(HookStatusPayload.self, from: data) {
                let now = Date().timeIntervalSince1970
                if payload.state == "approval" || payload.state == "stuck" || payload.state == "waiting_reply" {
                    payload.state = "idle"
                    payload.task = "已确认处理"
                    payload.updatedAt = now
                }
                if var sessions = payload.sessions {
                    for (sid, var entry) in sessions {
                        if entry.state == "approval" || entry.state == "stuck" || entry.state == "waiting_reply" {
                            entry.state = "idle"
                            entry.task = "已确认处理"
                            entry.updatedAt = now
                            sessions[sid] = entry
                        }
                    }
                    payload.sessions = sessions
                }
                if let encoded = try? JSONEncoder().encode(payload) {
                    try? encoded.write(to: file, options: .atomic)
                }
            }
        }
        refreshNow()
    }

    func triggerTestApprovalAlert() {
        let target = enabledSnapshots.first?.id ?? .agyApp
        let now = Date()
        let payload = HookStatusPayload(
            agent: target.rawValue,
            state: "approval",
            task: "测试审批提醒：等待你确认执行命令",
            detail: "这是一条测试提醒，点「跳转」或「已知晓」即可解除。",
            appName: defaultApps(for: target).first,
            pid: nil,
            updatedAt: now.timeIntervalSince1970
        )
        let file = statusDir.appendingPathComponent("\(target.rawValue).json")
        if let encoded = try? JSONEncoder().encode(payload) {
            try? encoded.write(to: file, options: .atomic)
        }
        acknowledgedUntil[target] = nil
        lastAlertDates[target] = nil
        refreshNow()
    }

    func jumpToAgent(_ agent: AgentID) {
        let snapshot = snapshots.first(where: { $0.id == agent })
        let candidates: [String]
        if let preferred = snapshot?.preferredAppName, !preferred.isEmpty {
            candidates = [preferred] + defaultApps(for: agent)
        } else {
            candidates = defaultApps(for: agent)
        }

        let running = NSWorkspace.shared.runningApplications
        for name in candidates {
            if let app = running.first(where: {
                ($0.localizedName ?? "").localizedCaseInsensitiveCompare(name) == .orderedSame
            }) {
                bringToFront(app: app)
                return
            }
        }

        let appPaths: [AgentID: String] = [
            .claudeApp: "/Applications/Claude.app",
            .claudeCli: "/System/Applications/Utilities/Terminal.app",
            .codex: "/System/Applications/Utilities/Terminal.app",
            .agyApp: "/Applications/Antigravity.app",
            .agyCli: "/System/Applications/Utilities/Terminal.app",
            .gemini: "/System/Applications/Utilities/Terminal.app",
            .muse: "/Applications/Muse.app",
            .cursor: "/Applications/Cursor.app",
            .windsurf: "/Applications/Windsurf.app",
            .opencode: "/System/Applications/Utilities/Terminal.app",
            .aider: "/System/Applications/Utilities/Terminal.app"
        ]
        if let path = appPaths[agent], FileManager.default.fileExists(atPath: path) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: config)
        }
    }

    private func bringToFront(app: NSRunningApplication) {
        if app.isHidden {
            app.unhide()
        }
        // macOS 14/15 reliable foreground activation from LSUIElement apps:
        // openApplication(at: bundleURL) raises existing windows and switches Spaces cleanly
        if let bundleURL = app.bundleURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: config) { _, _ in
                DispatchQueue.main.async {
                    app.activate(options: [.activateAllWindows])
                }
            }
        } else {
            app.activate(options: [.activateAllWindows])
        }
    }

    private func defaultApps(for agent: AgentID) -> [String] {
        switch agent {
        case .claudeApp: return ["Claude"]
        case .claudeCli: return ["iTerm2", "Terminal", "Ghostty", "Warp", "Cursor", "Visual Studio Code"]
        case .codex: return ["Codex", "iTerm2", "Terminal", "Ghostty", "Warp"]
        case .agyApp: return ["Antigravity"]
        case .agyCli, .gemini, .opencode, .aider: return ["iTerm2", "Terminal", "Ghostty", "Warp"]
        case .muse: return ["Muse"]
        case .cursor: return ["Cursor"]
        case .windsurf: return ["Windsurf"]
        }
    }

    func refreshNow() {
        let now = Date()

        if isDemoMode {
            let demoStates: [AgentWorkState] = [.idle, .working, .thinking, .waitingReply, .stuck, .approval, .working, .thinking, .waitingReply, .idle, .offline]
            snapshots = AgentID.allCases.enumerated().map { idx, agent in
                let st = demoStates[idx % demoStates.count]
                return AgentSnapshot(
                    id: agent,
                    state: st,
                    taskSummary: "演示状态：\(st.label)",
                    detailText: "可在菜单栏退出「演示模式」恢复真实监控",
                    stateSince: now.addingTimeInterval(-Double((idx + 1) * 19)),
                    lastUpdated: now,
                    sourceLabel: "演示模式",
                    preferredAppName: defaultApps(for: agent).first,
                    hubInfo: AIHubAgentInfo(),
                    quota: QuotaInfo(fiveHourPercent: Double((idx * 17 + 28) % 95), fiveHourReset: "2h 15m", weeklyPercent: Double((idx * 13 + 42) % 92), weeklyReset: "3d", updatedAt: now.timeIntervalSince1970),
                    isProcessRunning: st != .offline
                )
            }
            onSnapshotsUpdated?(snapshots)
            return
        }

        let procActivities = processMonitor.sample()
        let hubInfos = hubReader.readAll()
        let stuckSeconds = TimeInterval(stuckThresholdMinutes * 60)
        let waitingReplyExpireSeconds: TimeInterval = 15 * 60

        var nextSnapshots: [AgentSnapshot] = []

        for agent in AgentID.allCases {
            let proc = procActivities[agent] ?? ProcessActivity()
            let hub = hubInfos[agent.hubKey] ?? AIHubAgentInfo()
            let hook = readHookPayload(for: agent)

            var state: AgentWorkState = .offline
            var taskSummary = "未运行"
            var detailText = "当前未检测到运行中的进程"
            var sourceLabel = "进程检测"
            var preferredApp = proc.detectedAppName
            var lastUpdated = now

            let ackActive = (acknowledgedUntil[agent] ?? .distantPast) > now

            if let hook = hook {
                let hookDate = Date(timeIntervalSince1970: hook.updatedAt)
                let age = now.timeIntervalSince(hookDate)
                let parsed = AgentWorkState(rawValue: hook.state.lowercased()) ?? .idle

                if age < 1800 {
                    lastUpdated = hookDate
                    sourceLabel = "Hook 实时上报"
                    if let app = hook.appName, !app.isEmpty {
                        preferredApp = app
                    }

                    if parsed == .approval && !ackActive {
                        state = .approval
                        taskSummary = hook.task ?? "等待你的审批！"
                        detailText = hook.detail ?? "请切回对应窗口确认权限或审批弹窗"
                    } else if parsed == .stuck && !ackActive {
                        state = .stuck
                        taskSummary = hook.task ?? "疑似卡住"
                        detailText = hook.detail ?? "长时间无响应，建议切回查看"
                    } else if parsed == .waitingReply {
                        if !ackActive && age < waitingReplyExpireSeconds {
                            state = .waitingReply
                            taskSummary = hook.task ?? "已回复，等你回应～"
                            detailText = hook.detail ?? "本轮已结束，正在等你下一步指示"
                        } else {
                            state = proc.isRunning ? .idle : .offline
                            taskSummary = proc.isRunning ? "待命中" : "已休眠"
                            detailText = "上次回复已超过 15 分钟"
                        }
                    } else if parsed == .working || parsed == .thinking {
                        if age >= stuckSeconds && !ackActive {
                            state = .stuck
                            taskSummary = "已停滞 \(Int(age / 60)) 分钟：\(hook.task ?? "执行中")"
                            detailText = "超过 \(stuckThresholdMinutes) 分钟未收到新进展，可能卡在交互确认或长命令上"
                        } else {
                            state = parsed
                            taskSummary = hook.task ?? (parsed == .working ? "执行工具中..." : "思考规划中...")
                            detailText = hook.detail ?? "上次更新于 \(Int(max(0, age))) 秒前"
                        }
                    } else if parsed == .idle {
                        state = proc.isRunning ? .idle : .offline
                        taskSummary = hook.task ?? (proc.isRunning ? "待命中" : "已休眠")
                        detailText = hook.detail ?? (proc.isRunning ? "进程运行中，暂无活动任务" : "最近一次上报为空闲")
                    }
                }
            }

            if state == .offline || sourceLabel == "进程检测" {
                if proc.isBusy {
                    state = .working
                    taskSummary = hub.claimedTaskTitle ?? "活跃运行中"
                    detailText = "检测到 \(proc.detectedAppName ?? agent.displayName) 进程高活跃（\(proc.pidCount) 个进程）"
                    sourceLabel = "进程活跃检测"
                } else if proc.isRunning {
                    state = .idle
                    taskSummary = "运行中 · 待命"
                    detailText = "\(proc.detectedAppName ?? agent.displayName) 已打开，当前处于空闲状态"
                    sourceLabel = "进程检测"
                }
            }

            if hub.isClaimExpired && !ackActive && state != .approval && (agent == .claudeCli || agent == .agyApp || agent == .codex || agent == .muse) {
                state = .stuck
                taskSummary = "AI_Hub 任务超 2h 未更新"
                detailText = "认领任务「\(hub.claimedTaskTitle ?? "")」超过 2 小时无进展"
                sourceLabel = "AI_Hub 任务板"
            }

            if previousStates[agent] != state {
                stateStartDates[agent] = now
            }

            let snap = AgentSnapshot(
                id: agent,
                state: state,
                taskSummary: taskSummary,
                detailText: detailText,
                stateSince: stateStartDates[agent] ?? now,
                lastUpdated: lastUpdated,
                sourceLabel: sourceLabel,
                preferredAppName: preferredApp,
                hubInfo: hub,
                quota: readQuota(for: agent),
                isProcessRunning: proc.isRunning
            )

            let isEnabled = customization(for: agent).enabled
            if isEnabled && state.needsAttention && !ackActive {
                let wasAttending = previousStates[agent]?.needsAttention ?? false
                let lastAlert = lastAlertDates[agent] ?? .distantPast
                if !wasAttending || now.timeIntervalSince(lastAlert) > 60 {
                    lastAlertDates[agent] = now
                    fireStrongAlert(for: snap)
                }
            } else if isEnabled && state == .waitingReply && !ackActive {
                let prev = previousStates[agent]
                if prev == .working || prev == .thinking {
                    fireGentleReplyNotice(for: snap)
                }
            }

            previousStates[agent] = state
            nextSnapshots.append(snap)
        }

        snapshots = nextSnapshots
        onSnapshotsUpdated?(nextSnapshots)
    }

    private func readHookPayload(for agent: AgentID) -> HookStatusPayload? {
        for dir in [statusDir, legacyStatusDir] {
            let file = dir.appendingPathComponent("\(agent.rawValue).json")
            if let data = try? Data(contentsOf: file),
               let payload = try? JSONDecoder().decode(HookStatusPayload.self, from: data) {
                return payload
            }
        }
        return nil
    }

    private func readQuota(for agent: AgentID) -> QuotaInfo? {
        var candidates = [agent.rawValue]
        if agent == .claudeApp || agent == .claudeCli {
            candidates.append("claude")
        } else if agent == .agyApp || agent == .agyCli {
            candidates.append("agy")
            candidates.append("antigravity")
        }
        for name in candidates {
            let file = quotaDir.appendingPathComponent("\(name).json")
            if let data = try? Data(contentsOf: file),
               let info = try? JSONDecoder().decode(QuotaInfo.self, from: data),
               info.hasAnyValue {
                return info
            }
        }
        return nil
    }

    private func fireStrongAlert(for snapshot: AgentSnapshot) {
        onStrongAlert?(snapshot)
        guard !isMuted else { return }

        let soundName = (snapshot.state == .approval) ? "Glass" : "Pop"
        if let sound = NSSound(named: NSSound.Name(soundName)) {
            sound.volume = 0.55
            sound.play()
        }

        let title = (snapshot.state == .approval)
            ? "\(snapshot.id.displayName) 需要你的审批！"
            : "\(snapshot.id.displayName) 疑似卡住了"
        sendNotification(title: title, body: snapshot.taskSummary)
    }

    private func fireGentleReplyNotice(for snapshot: AgentSnapshot) {
        onGentleNotice?(snapshot)
        guard !isMuted else { return }

        if let sound = NSSound(named: NSSound.Name("Tink")) {
            sound.volume = 0.35
            sound.play()
        }
        sendNotification(title: "\(snapshot.id.displayName) 正在等你回复", body: snapshot.taskSummary)
    }

    private func sendNotification(title: String, body: String) {
        let safeBody = body
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let safeTitle = title
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let script = "display notification \"\(safeBody)\" with title \"AgentPets · \(safeTitle)\""
        DispatchQueue.global(qos: .utility).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            proc.arguments = ["-e", script]
            try? proc.run()
        }
    }
}
