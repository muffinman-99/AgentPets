import AppKit
import Combine
import SwiftUI

final class FloatingDeskPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: FloatingDeskPanel!
    private var detailPanel: FloatingDeskPanel!
    private var quotaPanel: FloatingDeskPanel!
    private var hostingView: NSHostingView<DeskView>!
    private var studioWindow: NSWindow?
    private var statusItem: NSStatusItem!
    private let engine = StatusEngine()
    private var cancellables = Set<AnyCancellable>()
    private var isVisible = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupFloatingPanel()
        setupPopupPanels()
        setupStatusBar()
        bindEngine()
    }

    private func preferredWidth() -> CGFloat {
        let count = max(1, engine.visibleSnapshots.count)
        let rowW = CGFloat(count) * engine.sizePreset.slotWidthEstimate + 24.0
        return max(292, rowW)
    }

    private func setupFloatingPanel() {
        let initialSize = NSSize(width: preferredWidth(), height: engine.sizePreset.collapsedHeight)
        let origin = loadSavedOrigin(size: initialSize)
        let frame = NSRect(origin: origin, size: initialSize)

        panel = FloatingDeskPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.delegate = self

        applyWindowLevel(engine.windowMode)

        let rootView = DeskView(engine: engine)
        hostingView = NSHostingView(rootView: rootView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        panel.contentView = hostingView

        panel.orderFrontRegardless()
    }

    private func setupPopupPanels() {
        detailPanel = FloatingDeskPanel(
            contentRect: NSRect(x: 0, y: 0, width: 294, height: 168),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        detailPanel.isOpaque = false
        detailPanel.backgroundColor = .clear
        detailPanel.hasShadow = false
        detailPanel.level = .statusBar
        detailPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        detailPanel.hidesOnDeactivate = false
        detailPanel.contentView = NSHostingView(rootView: DetailPopupHostView(engine: engine))

        quotaPanel = FloatingDeskPanel(
            contentRect: NSRect(x: 0, y: 0, width: 210, height: 84),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        quotaPanel.isOpaque = false
        quotaPanel.backgroundColor = .clear
        quotaPanel.hasShadow = false
        quotaPanel.ignoresMouseEvents = true
        quotaPanel.level = .statusBar
        quotaPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        quotaPanel.hidesOnDeactivate = false
        quotaPanel.contentView = NSHostingView(rootView: QuotaTooltipHostView(engine: engine))
    }

    private func bindEngine() {
        engine.$selectedAgent
            .receive(on: RunLoop.main)
            .sink { [weak self] selected in
                self?.updateDetailPopup(for: selected)
            }
            .store(in: &cancellables)

        engine.$hoveredAgent
            .receive(on: RunLoop.main)
            .sink { [weak self] hovered in
                self?.updateQuotaTooltip(for: hovered)
            }
            .store(in: &cancellables)

        engine.onWindowModeChanged = { [weak self] mode in
            self?.applyWindowLevel(mode)
        }

        engine.onLayoutChanged = { [weak self] in
            guard let self else { return }
            self.resizeMainPanelOnly()
            self.rebuildMenu()
        }

        engine.onStrongAlert = { [weak self] snap in
            guard let self else { return }
            self.isVisible = true
            self.panel.level = .statusBar
            self.panel.orderFrontRegardless()
            self.engine.selectAgent(snap.id, autoCloseSeconds: 8.0)
        }

        engine.onGentleNotice = { [weak self] _ in
            guard let self, self.isVisible else { return }
            self.panel.orderFrontRegardless()
        }

        engine.onSnapshotsUpdated = { [weak self] snapshots in
            self?.updateStatusBarIcon(snapshots: snapshots)
            if self?.engine.hideOfflineAgents == true {
                self?.resizeMainPanelOnly()
            }
        }
    }

    /// Resizes only the pet bar itself when count or size preset changes — NEVER on click or hover!
    private func resizeMainPanelOnly() {
        let targetHeight = engine.sizePreset.collapsedHeight
        let targetWidth = preferredWidth()
        var frame = panel.frame
        if abs(frame.width - targetWidth) < 0.5 && abs(frame.height - targetHeight) < 0.5 {
            return
        }
        let oldRight = frame.origin.x + frame.size.width
        frame.size = NSSize(width: targetWidth, height: targetHeight)
        frame.origin.x = oldRight - targetWidth
        if let screen = panel.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            if frame.maxX > visible.maxX - 8 { frame.origin.x = visible.maxX - frame.width - 8 }
            if frame.minX < visible.minX + 8 { frame.origin.x = visible.minX + 8 }
        }
        panel.setFrame(frame, display: true, animate: false)
    }

    private func positionPopup(_ popup: NSPanel, size: NSSize) {
        let anchor = panel.frame
        let screen = (panel.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x = anchor.midX - size.width / 2.0
        x = max(screen.minX + 8, min(x, screen.maxX - size.width - 8))

        // Prefer placing ABOVE the pet bar when near bottom; place BELOW if near top
        let spaceAbove = screen.maxY - anchor.maxY
        let y: CGFloat
        if spaceAbove >= size.height + 6 {
            y = anchor.maxY + 4
        } else {
            y = max(screen.minY + 8, anchor.minY - size.height - 4)
        }
        popup.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }

    private func updateDetailPopup(for selected: AgentID?) {
        guard isVisible, let selected else {
            detailPanel.orderOut(nil)
            return
        }
        quotaPanel.orderOut(nil)
        let hasQuota = engine.snapshots.first(where: { $0.id == selected })?.quota?.hasAnyValue ?? false
        positionPopup(detailPanel, size: NSSize(width: 294, height: hasQuota ? 204 : 168))
        detailPanel.orderFrontRegardless()
    }

    private func updateQuotaTooltip(for hovered: AgentID?) {
        guard isVisible,
              engine.selectedAgent == nil,
              let hovered,
              let snap = engine.snapshots.first(where: { $0.id == hovered }),
              let quota = snap.quota,
              quota.hasAnyValue else {
            quotaPanel.orderOut(nil)
            return
        }
        positionPopup(quotaPanel, size: NSSize(width: 210, height: 86))
        quotaPanel.orderFrontRegardless()
    }

    private func applyWindowLevel(_ mode: DeskWindowMode) {
        switch mode {
        case .floating:
            panel.level = .floating
        case .desktop:
            let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
            panel.level = NSWindow.Level(rawValue: desktopLevel)
        }
    }

    private func loadSavedOrigin(size: NSSize) -> NSPoint {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "AgentPets.posX") != nil,
           defaults.object(forKey: "AgentPets.posY") != nil {
            var pt = NSPoint(
                x: defaults.double(forKey: "AgentPets.posX"),
                y: defaults.double(forKey: "AgentPets.posY")
            )
            if let screen = NSScreen.main {
                let visible = screen.visibleFrame
                if pt.x + size.width > visible.maxX - 8 {
                    pt.x = visible.maxX - size.width - 20
                }
            }
            return pt
        }
        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            return NSPoint(
                x: visible.maxX - size.width - 24,
                y: visible.minY + 24
            )
        }
        return NSPoint(x: 800, y: 120)
    }

    func windowDidMove(_ notification: Notification) {
        guard (notification.object as? NSWindow) === panel else { return }
        let origin = panel.frame.origin
        UserDefaults.standard.set(origin.x, forKey: "AgentPets.posX")
        UserDefaults.standard.set(origin.y, forKey: "AgentPets.posY")
    }

    // MARK: - Menu Bar

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusBarIcon(snapshots: engine.snapshots)
        rebuildMenu()
    }

    private func updateStatusBarIcon(snapshots: [AgentSnapshot]) {
        guard let button = statusItem?.button else { return }
        let enabled = engine.enabledSnapshots

        let attentionCount = enabled.filter { $0.state.needsAttention }.count
        let waitingCount = enabled.filter { $0.state == .waitingReply }.count
        let workingCount = enabled.filter { $0.state == .working || $0.state == .thinking }.count

        if attentionCount > 0 {
            button.image = NSImage(systemSymbolName: "exclamationmark.bubble.fill", accessibilityDescription: "AgentPets Alert")
            button.contentTintColor = NSColor(Color(hex: "#FF4D6D"))
            button.title = " \(attentionCount)"
        } else if waitingCount > 0 {
            button.image = NSImage(systemSymbolName: "questionmark.bubble.fill", accessibilityDescription: "AgentPets Waiting Reply")
            button.contentTintColor = NSColor(Color(hex: "#22D3EE"))
            button.title = " \(waitingCount)"
        } else if workingCount > 0 {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "AgentPets Working")
            button.contentTintColor = NSColor(Color(hex: "#4ADE80"))
            button.title = ""
        } else {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "AgentPets Idle")
            button.contentTintColor = nil
            button.title = ""
        }
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        let header = NSMenuItem(title: "✦ AgentPets · 实时状态", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        for snap in engine.enabledSnapshots {
            let dot: String
            switch snap.state {
            case .approval: dot = "🔴"
            case .stuck: dot = "🟡"
            case .waitingReply: dot = "💬"
            case .working: dot = "🟢"
            case .thinking: dot = "🔵"
            case .idle: dot = "⚪️"
            case .offline: dot = "⚫️"
            }
            let item = NSMenuItem(
                title: "\(dot) \(snap.id.displayName) · \(snap.state.label)",
                action: #selector(menuJumpAgent(_:)),
                keyEquivalent: ""
            )
            item.representedObject = snap.id.rawValue
            item.target = self
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let studioItem = NSMenuItem(
            title: "精灵与饰品工坊...",
            action: #selector(openPetStudio),
            keyEquivalent: ","
        )
        studioItem.target = self
        menu.addItem(studioItem)

        // Size submenu
        let sizeMenu = NSMenu()
        for preset in PetSizePreset.allCases {
            let opt = NSMenuItem(
                title: preset.rawValue,
                action: #selector(setSizePreset(_:)),
                keyEquivalent: ""
            )
            opt.representedObject = preset.rawValue
            opt.state = (engine.sizePreset == preset) ? .on : .off
            opt.target = self
            sizeMenu.addItem(opt)
        }
        let sizeRoot = NSMenuItem(title: "小精灵尺寸（当前：\(engine.sizePreset.rawValue)）", action: nil, keyEquivalent: "")
        sizeRoot.submenu = sizeMenu
        menu.addItem(sizeRoot)

        // Background style submenu
        let bgMenu = NSMenu()
        for style in DeskBackgroundStyle.allCases {
            let opt = NSMenuItem(
                title: style.rawValue,
                action: #selector(setBackgroundStyle(_:)),
                keyEquivalent: ""
            )
            opt.representedObject = style.rawValue
            opt.state = (engine.backgroundStyle == style) ? .on : .off
            opt.target = self
            bgMenu.addItem(opt)
        }
        let bgRoot = NSMenuItem(title: "背景样式（当前：\(engine.backgroundStyle.rawValue)）", action: nil, keyEquivalent: "")
        bgRoot.submenu = bgMenu
        menu.addItem(bgRoot)

        let toggleItem = NSMenuItem(
            title: isVisible ? "隐藏桌面小精灵" : "显示桌面小精灵",
            action: #selector(toggleVisibility),
            keyEquivalent: "h"
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        let hideOffItem = NSMenuItem(
            title: engine.hideOfflineAgents ? "✓ 仅显示活跃/运行中的小精灵" : "仅显示活跃/运行中的小精灵（更紧凑）",
            action: #selector(toggleHideOffline),
            keyEquivalent: ""
        )
        hideOffItem.target = self
        menu.addItem(hideOffItem)

        let levelTitle = engine.windowMode == .floating
            ? "切换为「贴在桌面底层」"
            : "切换为「悬浮置顶」"
        let levelItem = NSMenuItem(title: levelTitle, action: #selector(toggleWindowMode), keyEquivalent: "t")
        levelItem.target = self
        menu.addItem(levelItem)

        let muteItem = NSMenuItem(
            title: engine.isMuted ? "取消静音 / 关闭勿扰" : "静音 / 勿扰模式",
            action: #selector(toggleMute),
            keyEquivalent: "m"
        )
        muteItem.target = self
        menu.addItem(muteItem)

        let stuckMenu = NSMenu()
        for mins in [2, 3, 5, 10] {
            let opt = NSMenuItem(
                title: "\(mins) 分钟\(mins == 3 ? " (默认)" : "")",
                action: #selector(setStuckMinutes(_:)),
                keyEquivalent: ""
            )
            opt.tag = mins
            opt.state = (engine.stuckThresholdMinutes == mins) ? .on : .off
            opt.target = self
            stuckMenu.addItem(opt)
        }
        let stuckRoot = NSMenuItem(title: "卡住判定阈值（当前 \(engine.stuckThresholdMinutes) 分钟）", action: nil, keyEquivalent: "")
        stuckRoot.submenu = stuckMenu
        menu.addItem(stuckRoot)

        menu.addItem(.separator())

        let demoItem = NSMenuItem(
            title: engine.isDemoMode ? "✓ 退出演示模式（恢复真实监控）" : "演示模式（预览全部状态动画）",
            action: #selector(toggleDemoMode),
            keyEquivalent: "d"
        )
        demoItem.target = self
        menu.addItem(demoItem)

        let testAlertItem = NSMenuItem(
            title: "测试一次「需审批」强提醒",
            action: #selector(testApprovalAlert),
            keyEquivalent: ""
        )
        testAlertItem.target = self
        menu.addItem(testAlertItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 AgentPets", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func openPetStudio() {
        if let win = studioWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let view = PetStudioView(engine: engine)
        let hosting = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: hosting)
        win.title = "AgentPets · 精灵与饰品工坊"
        win.styleMask = [.titled, .closable]
        win.isReleasedWhenClosed = false
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        studioWindow = win
    }

    @objc private func setSizePreset(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let preset = PetSizePreset(rawValue: raw) else { return }
        engine.sizePreset = preset
        rebuildMenu()
    }

    @objc private func setBackgroundStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = DeskBackgroundStyle(rawValue: raw) else { return }
        engine.backgroundStyle = style
        rebuildMenu()
    }

    @objc private func menuJumpAgent(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let agent = AgentID(rawValue: raw) else { return }
        engine.jumpToAgent(agent)
    }

    @objc private func toggleVisibility() {
        isVisible.toggle()
        if isVisible {
            applyWindowLevel(engine.windowMode)
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
            detailPanel.orderOut(nil)
            quotaPanel.orderOut(nil)
        }
        rebuildMenu()
    }

    @objc private func toggleHideOffline() {
        engine.hideOfflineAgents.toggle()
        rebuildMenu()
    }

    @objc private func toggleWindowMode() {
        engine.windowMode = (engine.windowMode == .floating) ? .desktop : .floating
        if isVisible {
            applyWindowLevel(engine.windowMode)
            panel.orderFrontRegardless()
        }
        rebuildMenu()
    }

    @objc private func toggleMute() {
        engine.isMuted.toggle()
        rebuildMenu()
    }

    @objc private func setStuckMinutes(_ sender: NSMenuItem) {
        engine.stuckThresholdMinutes = sender.tag
        rebuildMenu()
    }

    @objc private func toggleDemoMode() {
        engine.isDemoMode.toggle()
        rebuildMenu()
    }

    @objc private func testApprovalAlert() {
        engine.triggerTestApprovalAlert()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

@main
struct AgentPetsMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
