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
    /// Providers the user explicitly opted into. Empty (the default) means no quota queries at all.
    @Published private(set) var quotaProviders: Set<String> = []
    @Published private(set) var isRefreshingQuota = false
    /// Personal task-board integration (~/AI_Hub), off unless switched on
    @Published var aiHubEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(aiHubEnabled, forKey: "AgentPets.aiHubEnabled")
            refreshNow()
        }
    }
    private var lastQuotaRefresh = Date.distantPast
    private var quotaTimer: Timer?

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
    /// "Waiting reply" reports up to this timestamp have been seen by the user
    private var seenReplyUpTo: [AgentID: TimeInterval] = [:]
    private var replyGlances: [AgentID: Int] = [:]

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

        if UserDefaults.standard.bool(forKey: "AgentPets.aiHubEnabled") {
            self.aiHubEnabled = true
        }
        self.quotaProviders = Set(UserDefaults.standard.stringArray(forKey: "AgentPets.quotaProviders") ?? [])

        refreshNow()
        startTimers()
        refreshQuota(minimumAge: 1)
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
        quotaTimer?.invalidate()
        quotaTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshQuota(minimumAge: 240)
            }
        }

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
                    payload.task = L("已确认处理", "Acknowledged")
                    payload.updatedAt = now
                }
                if var sessions = payload.sessions {
                    for (sid, var entry) in sessions {
                        if entry.state == "approval" || entry.state == "stuck" || entry.state == "waiting_reply" {
                            entry.state = "idle"
                            entry.task = L("已确认处理", "Acknowledged")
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
            task: L("测试审批提醒：等待你确认执行命令", "Test alert: waiting for you to approve a command"),
            detail: L("这是一条测试提醒，点「跳转」或「已知晓」即可解除。", "This is a test. Press Open or Got it to clear it."),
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
                    taskSummary: L("演示状态：\(st.label)", "Demo: \(st.label)"),
                    detailText: L("在菜单栏关闭「演示模式」即恢复", "Turn Demo off in the menu bar to resume"),
                    stateSince: now.addingTimeInterval(-Double((idx + 1) * 19)),
                    lastUpdated: now,
                    sourceLabel: L("演示模式", "Demo"),
                    preferredAppName: defaultApps(for: agent).first,
                    hubInfo: AIHubAgentInfo(),
                    quota: QuotaInfo(updatedAt: now.timeIntervalSince1970, fiveHourPercent: Double((idx * 17 + 28) % 95), fiveHourReset: "2h 15m", weeklyPercent: Double((idx * 13 + 42) % 92), weeklyReset: "3d"),
                    isProcessRunning: st != .offline
                )
            }
            onSnapshotsUpdated?(snapshots)
            return
        }

        let procActivities = processMonitor.sample()
        let hubInfos = aiHubEnabled ? hubReader.readAll() : [:]
        let stuckSeconds = TimeInterval(stuckThresholdMinutes * 60)
        let waitingReplyExpireSeconds: TimeInterval = 15 * 60

        var nextSnapshots: [AgentSnapshot] = []

        for agent in AgentID.allCases {
            let proc = procActivities[agent] ?? ProcessActivity()
            let hub = hubInfos[agent.hubKey] ?? AIHubAgentInfo()
            let hook = readHookPayload(for: agent)

            var state: AgentWorkState = .offline
            var taskSummary = L("未运行", "Not running")
            var detailText = L("当前未检测到运行中的进程", "No running process found")
            var sourceLabel = L("进程检测", "Process scan")
            var preferredApp = proc.detectedAppName
            var lastUpdated = now

            let ackActive = (acknowledgedUntil[agent] ?? .distantPast) > now

            if let hook = hook {
                let hookDate = Date(timeIntervalSince1970: hook.updatedAt)
                let age = now.timeIntervalSince(hookDate)
                let parsed = AgentWorkState(rawValue: hook.state.lowercased()) ?? .idle

                if age < 1800 {
                    lastUpdated = hookDate
                    sourceLabel = L("Hook 实时上报", "Live report")
                    if let app = hook.appName, !app.isEmpty {
                        preferredApp = app
                    }

                    if parsed == .approval && !ackActive {
                        state = .approval
                        taskSummary = hook.task ?? L("等待你的审批！", "Waiting for your approval!")
                        detailText = hook.detail ?? L("请切回对应窗口确认权限或审批弹窗", "Switch to the window and answer the prompt")
                    } else if parsed == .stuck && !ackActive {
                        state = .stuck
                        taskSummary = hook.task ?? L("疑似卡住", "May be stuck")
                        detailText = hook.detail ?? L("长时间无响应，建议切回查看", "No response for a while, take a look")
                    } else if parsed == .waitingReply {
                        let seen = hasSeenReply(agent: agent, appName: preferredApp, reportedAt: hook.updatedAt)
                        if seen {
                            state = proc.isRunning ? .idle : .offline
                            taskSummary = proc.isRunning ? L("待命中", "Standing by") : L("已休眠", "Asleep")
                            detailText = L("上次回复你已看过", "You've seen the last reply")
                        } else if !ackActive && age < waitingReplyExpireSeconds {
                            state = .waitingReply
                            taskSummary = hook.task ?? L("已回复，等你回应～", "Replied, your turn")
                            detailText = hook.detail ?? L("本轮已结束，正在等你下一步指示", "Turn finished, waiting for you")
                        } else {
                            state = proc.isRunning ? .idle : .offline
                            taskSummary = proc.isRunning ? L("待命中", "Standing by") : L("已休眠", "Asleep")
                            detailText = L("上次回复已超过 15 分钟", "Last reply was over 15 minutes ago")
                        }
                    } else if !ackActive && isAwaitingCommandApproval(hook, now: now) {
                        state = .approval
                        taskSummary = L("等你允许执行命令", "Waiting for you to allow a command")
                        detailText = L("命令还没有启动，请切回对应窗口确认", "The command hasn't started; check the window")
                    } else if parsed == .working || parsed == .thinking {
                        if age >= stuckSeconds && !proc.isRunning {
                            state = .offline
                        } else if age >= stuckSeconds && !ackActive {
                            state = .stuck
                            let what = hook.task ?? L("执行中", "working")
                            taskSummary = L("已停滞 \(Int(age / 60)) 分钟：\(what)", "No progress for \(Int(age / 60)) min: \(what)")
                            detailText = L("超过 \(stuckThresholdMinutes) 分钟未收到新进展，可能卡在交互确认或长命令上", "Nothing new for over \(stuckThresholdMinutes) min; maybe a prompt or a long command")
                        } else {
                            state = parsed
                            taskSummary = hook.task ?? (parsed == .working ? L("执行工具中...", "Running a tool...") : L("思考规划中...", "Thinking..."))
                            detailText = hook.detail ?? L("上次更新于 \(Int(max(0, age))) 秒前", "Updated \(Int(max(0, age)))s ago")
                        }
                    } else if parsed == .idle {
                        state = proc.isRunning ? .idle : .offline
                        taskSummary = hook.task ?? (proc.isRunning ? L("待命中", "Standing by") : L("已休眠", "Asleep"))
                        detailText = hook.detail ?? (proc.isRunning ? L("进程运行中，暂无活动任务", "Running, no active task") : L("最近一次上报为空闲", "Last report was idle"))
                    }
                }
            }

            if state == .offline || sourceLabel == L("进程检测", "Process scan") {
                if proc.isBusy {
                    state = .working
                    taskSummary = hub.claimedTaskTitle ?? L("活跃运行中", "Busy")
                    let name = proc.detectedAppName ?? agent.displayName
                    detailText = L("检测到 \(name) 进程高活跃（\(proc.pidCount) 个进程）", "\(name) is busy (\(proc.pidCount) processes)")
                    sourceLabel = L("进程活跃检测", "Activity scan")
                } else if proc.isRunning {
                    state = .idle
                    taskSummary = L("运行中 · 待命", "Running · standing by")
                    let name = proc.detectedAppName ?? agent.displayName
                    detailText = L("\(name) 已打开，当前处于空闲状态", "\(name) is open and idle")
                    sourceLabel = L("进程检测", "Process scan")
                }
            }

            if hub.isClaimExpired && !ackActive && state != .approval && (agent == .claudeCli || agent == .agyApp || agent == .codex || agent == .muse) {
                state = .stuck
                taskSummary = L("AI_Hub 任务超 2h 未更新", "AI_Hub task not updated for 2h")
                let claim = hub.claimedTaskTitle ?? ""
                detailText = L("认领任务「\(claim)」超过 2 小时无进展", "Claimed task \"\(claim)\" has had no update for 2h")
                sourceLabel = L("AI_Hub 任务板", "AI_Hub board")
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
                let repeatDue = state == .approval && now.timeIntervalSince(lastAlert) > 60
                if (!wasAttending && now.timeIntervalSince(lastAlert) > 60) || repeatDue {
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

    /// A command announced over 4s ago with no process to show for it is waiting on a permission prompt.
    private func isAwaitingCommandApproval(_ hook: HookStatusPayload, now: Date) -> Bool {
        (hook.sessions ?? [:]).values.contains { entry in
            guard entry.pendingCommand == true, let pid = entry.pid else { return false }
            let age = now.timeIntervalSince1970 - entry.updatedAt
            return age >= 4 && age < 1800 && !ProcessMonitor.hasSpawned(pid, since: entry.updatedAt)
        }
    }

    /// Read receipt: the agent's app stays frontmost, with the user active, for two polls (~4s).
    /// It cannot tell which tab or conversation is on screen.
    private func hasSeenReply(agent: AgentID, appName: String?, reportedAt: TimeInterval) -> Bool {
        if (seenReplyUpTo[agent] ?? 0) >= reportedAt { return true }

        let front = NSWorkspace.shared.frontmostApplication
        let frontNames = [front?.localizedName, front?.bundleURL?.deletingPathExtension().lastPathComponent]
            .compactMap { $0?.lowercased() }
        let anyInput = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)

        guard let appName, frontNames.contains(appName.lowercased()), idle < 60 else {
            replyGlances[agent] = 0
            return false
        }
        replyGlances[agent, default: 0] += 1
        guard replyGlances[agent, default: 0] >= 2 else { return false }
        replyGlances[agent] = 0
        seenReplyUpTo[agent] = reportedAt
        return true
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
               !info.rows.isEmpty || info.note != nil {
                return info
            }
        }
        return nil
    }

    // MARK: - Quota refresh

    func setQuotaProvider(_ provider: QuotaProvider, enabled: Bool) {
        if enabled {
            quotaProviders.insert(provider.rawValue)
        } else {
            quotaProviders.remove(provider.rawValue)
            removeQuotaFile(provider.rawValue)
        }
        UserDefaults.standard.set(quotaProviders.sorted(), forKey: "AgentPets.quotaProviders")
        refreshQuota()
        refreshNow()
    }

    private func removeQuotaFile(_ pool: String) {
        try? FileManager.default.removeItem(at: quotaDir.appendingPathComponent("\(pool).json"))
    }

    /// Runs `agent-pets-report --refresh-quota` off the main thread, at most one at a time.
    func refreshQuota(minimumAge: TimeInterval = 0) {
        guard !quotaProviders.isEmpty,
              !isRefreshingQuota,
              Date().timeIntervalSince(lastQuotaRefresh) >= minimumAge else { return }

        let installed = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/bin/agent-pets-report")
        guard let script = Bundle.main.url(forResource: "agent-pets-report", withExtension: "py")
                ?? (FileManager.default.fileExists(atPath: installed.path) ? installed : nil) else { return }

        isRefreshingQuota = true
        lastQuotaRefresh = Date()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        let requested = quotaProviders
        proc.arguments = ["python3", script.path, "--refresh-quota"] + requested.sorted()
        proc.terminationHandler = { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.isRefreshingQuota = false
                // A provider switched off while this query was running must not leave data behind
                requested.subtracting(self.quotaProviders).forEach(self.removeQuotaFile)
                self.refreshNow()
                if !self.quotaProviders.subtracting(requested).isEmpty {
                    self.refreshQuota()
                }
            }
        }
        do { try proc.run() } catch { isRefreshingQuota = false }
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
            ? L("\(snapshot.id.displayName) 需要你的审批！", "\(snapshot.id.displayName) needs your approval!")
            : L("\(snapshot.id.displayName) 疑似卡住了", "\(snapshot.id.displayName) may be stuck")
        sendNotification(title: title, body: snapshot.taskSummary)
    }

    private func fireGentleReplyNotice(for snapshot: AgentSnapshot) {
        onGentleNotice?(snapshot)
        guard !isMuted else { return }

        if let sound = NSSound(named: NSSound.Name("Tink")) {
            sound.volume = 0.35
            sound.play()
        }
        sendNotification(title: L("\(snapshot.id.displayName) 正在等你回复", "\(snapshot.id.displayName) is waiting for you"), body: snapshot.taskSummary)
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
