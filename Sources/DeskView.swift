import AppKit
import SwiftUI

/// Native mouse handler that cleanly separates dragging (>5pt) from single-click and double-click,
/// avoiding macOS isMovableByWindowBackground swallowing clicks on 1px mouse jitter.
struct PetClickDragOverlay: NSViewRepresentable {
    var onSingleClick: () -> Void
    var onDoubleClick: () -> Void
    var onHoverChanged: (Bool) -> Void

    func makeNSView(context: Context) -> ClickDragNSView {
        let v = ClickDragNSView()
        v.onSingleClick = onSingleClick
        v.onDoubleClick = onDoubleClick
        v.onHoverChanged = onHoverChanged
        return v
    }

    func updateNSView(_ nsView: ClickDragNSView, context: Context) {
        nsView.onSingleClick = onSingleClick
        nsView.onDoubleClick = onDoubleClick
        nsView.onHoverChanged = onHoverChanged
    }

    final class ClickDragNSView: NSView {
        var onSingleClick: (() -> Void)?
        var onDoubleClick: (() -> Void)?
        var onHoverChanged: ((Bool) -> Void)?
        private var trackingArea: NSTrackingArea?
        private var mouseDownScreenPoint: NSPoint = .zero
        private var windowStartOrigin: NSPoint = .zero
        private var isDragging = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            onHoverChanged?(true)
        }

        override func mouseExited(with event: NSEvent) {
            onHoverChanged?(false)
        }

        override func mouseDown(with event: NSEvent) {
            mouseDownScreenPoint = NSEvent.mouseLocation
            windowStartOrigin = window?.frame.origin ?? .zero
            isDragging = false
        }

        override func mouseDragged(with event: NSEvent) {
            let current = NSEvent.mouseLocation
            let dx = current.x - mouseDownScreenPoint.x
            let dy = current.y - mouseDownScreenPoint.y
            if !isDragging && hypot(dx, dy) > 5.0 {
                isDragging = true
            }
            if isDragging, let win = window {
                win.setFrameOrigin(NSPoint(x: windowStartOrigin.x + dx, y: windowStartOrigin.y + dy))
            }
        }

        override func mouseUp(with event: NSEvent) {
            if isDragging {
                isDragging = false
                if let win = window {
                    UserDefaults.standard.set(win.frame.origin.x, forKey: "AgentPets.posX")
                    UserDefaults.standard.set(win.frame.origin.y, forKey: "AgentPets.posY")
                }
                return
            }
            if event.clickCount >= 2 {
                onDoubleClick?()
            } else {
                onSingleClick?()
            }
        }
    }
}

struct DeskView: View {
    @ObservedObject var engine: StatusEngine

    var body: some View {
        let preset = engine.sizePreset
        HStack(spacing: preset.slotSpacing) {
            ForEach(engine.visibleSnapshots) { snap in
                let custom = engine.customization(for: snap.id)
                AgentSpriteSlot(
                    snapshot: snap,
                    frame: engine.animFrame,
                    preset: preset,
                    accessory: custom.accessory,
                    colorTint: custom.colorTint,
                    isSelected: engine.selectedAgent == snap.id,
                    isHovered: engine.hoveredAgent == snap.id
                )
                .overlay(
                    PetClickDragOverlay(
                        onSingleClick: {
                            if engine.selectedAgent == snap.id {
                                engine.selectAgent(nil)
                            } else {
                                engine.selectAgent(snap.id, autoCloseSeconds: 5.0)
                            }
                        },
                        onDoubleClick: {
                            engine.selectAgent(nil)
                            engine.jumpToAgent(snap.id)
                        },
                        onHoverChanged: { inside in
                            if inside {
                                engine.hoveredAgent = snap.id
                            } else if engine.hoveredAgent == snap.id {
                                engine.hoveredAgent = nil
                            }
                        }
                    )
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .background(deskRowBackground(style: engine.backgroundStyle))
        .background(Color.clear)
    }

    @ViewBuilder
    private func deskRowBackground(style: DeskBackgroundStyle) -> some View {
        switch style {
        case .transparent:
            Color.clear
        case .frosted:
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(hex: "#141824").opacity(0.32))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.22), radius: 8, x: 0, y: 3)
        case .darkCard:
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(hex: "#141824").opacity(0.88))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.32), radius: 10, x: 0, y: 4)
        }
    }
}

struct DetailPopupHostView: View {
    @ObservedObject var engine: StatusEngine

    var body: some View {
        Group {
            if let selectedId = engine.selectedAgent,
               let snap = engine.snapshots.first(where: { $0.id == selectedId }) {
                AgentDetailDrawer(
                    snapshot: snap,
                    onJump: {
                        engine.jumpToAgent(snap.id)
                        engine.selectAgent(nil)
                    },
                    onAck: {
                        engine.acknowledge(agent: snap.id)
                        engine.selectAgent(nil)
                    },
                    onClose: {
                        engine.selectAgent(nil)
                    }
                )
                .onHover { inside in
                    engine.isDrawerHovered = inside
                }
            } else {
                Color.clear
            }
        }
        .padding(8)
        .background(Color.clear)
    }
}

struct QuotaRows: View {
    let quota: QuotaInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            let rows = quota.rows
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if let group = row.group, index == 0 || rows[index - 1].group != group {
                    Text(group)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.55))
                }
                quotaRow(row)
            }
            if let note = quota.note ?? (rows.isEmpty ? L("上次记录已过期，等待更新", "Last record expired, waiting for an update") : nil) {
                Text(note)
                    .font(.system(size: 9.5))
                    .foregroundColor(.white.opacity(0.6))
            }
            if !rows.isEmpty {
                Text(L("已用比例 · 右侧为重置倒计时", "Used · time until reset on the right"))
                    .font(.system(size: 8.5))
                    .foregroundColor(.white.opacity(0.4))
                if !quota.ageDisplay.isEmpty {
                    Text(quota.isStale ? L("\(quota.ageDisplay) · 可能已过旧", "\(quota.ageDisplay) · may be outdated") : quota.ageDisplay)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(quota.isStale ? Color(hex: "#FBBF24") : .white.opacity(0.7))
                }
            }
        }
    }

    private func quotaRow(_ row: QuotaWindow) -> some View {
        let clamped = min(100, max(0, row.percent))
        let barColor = Color(hex: clamped >= 85 ? "#FF5C77" : (clamped >= 60 ? "#FBBF24" : "#4ADE80"))
        return HStack(spacing: 6) {
            Text(row.displayLabel)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.75))
                .lineLimit(1)
                .frame(width: 34, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2.5).fill(Color.white.opacity(0.14))
                    RoundedRectangle(cornerRadius: 2.5).fill(barColor)
                        .frame(width: max(2, geo.size.width * CGFloat(clamped / 100.0)))
                }
            }
            .frame(height: 5)
            Text("\(Int(clamped.rounded()))%")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(barColor)
                .frame(width: 30, alignment: .trailing)
            Text(row.resetDisplay)
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(.white.opacity(0.55))
                .lineLimit(1)
                .frame(width: 46, alignment: .trailing)
        }
    }
}

/// Shown on hover for every pet, with or without quota data.
struct HoverCard: View {
    let snapshot: AgentSnapshot

    var enabledProviders: Set<String> = []

    private var missingQuotaText: String {
        let provider: QuotaProvider?
        switch snapshot.id {
        case .claudeApp, .claudeCli: provider = .claude
        case .agyApp, .agyCli: provider = .agy
        case .codex: provider = .codex
        default: provider = nil
        }
        if let provider, !enabledProviders.contains(provider.rawValue) {
            return L("额度查询未开启（菜单栏 ✦ → 设置引导）", "Usage bars are off (✦ menu → Setup)")
        }
        switch snapshot.id {
        case .muse:
            return L("暂无数据：让 Muse 写入额度文件后显示", "No data yet: ask Muse to write its usage file")
        case .claudeApp, .claudeCli, .agyApp, .agyCli:
            return L("额度读取中…（需安装并登录对应 CLI）", "Reading usage… (needs the CLI installed and signed in)")
        case .codex:
            return L("暂无额度记录，用一次 Codex 后出现", "No record yet, appears after you use Codex")
        default:
            return L("该 Agent 暂不支持自动读取额度", "Usage can't be read for this agent")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Circle().fill(snapshot.state.badgeColor).frame(width: 6, height: 6)
                Text(snapshot.id.displayName)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.95))
                Spacer()
                Text(snapshot.state.label)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundColor(.white.opacity(0.65))
            }
            Text(snapshot.taskSummary)
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.75))
                .lineLimit(1)

            if let quota = snapshot.quota {
                QuotaRows(quota: quota)
            } else {
                Text(missingQuotaText)
                    .font(.system(size: 9.5))
                    .foregroundColor(.white.opacity(0.5))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: 240)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(Color(hex: "#141824").opacity(0.94))
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                )
        )
        .shadow(color: .black.opacity(0.36), radius: 8, x: 0, y: 3)
        .padding(8)
    }
}

struct AgentSpriteSlot: View {
    let snapshot: AgentSnapshot
    let frame: Int
    let preset: PetSizePreset
    let accessory: PetAccessory
    let colorTint: PetColorTint
    let isSelected: Bool
    let isHovered: Bool

    var body: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .topTrailing) {
                PixelSpriteView(
                    agent: snapshot.id,
                    state: snapshot.state,
                    frame: frame,
                    pixelSize: preset.pixelSize,
                    accessory: accessory,
                    colorTint: colorTint
                )
                .frame(width: preset.spriteFrame, height: preset.spriteFrame)
                .background(
                    Group {
                        if snapshot.state.needsAttention {
                            Circle()
                                .fill(snapshot.state.badgeColor.opacity(frame % 2 == 0 ? 0.30 : 0.12))
                                .blur(radius: 6)
                        } else if snapshot.state == .waitingReply {
                            Circle()
                                .fill(snapshot.state.badgeColor.opacity(frame % 4 < 2 ? 0.24 : 0.10))
                                .blur(radius: 5)
                        } else if isSelected || isHovered {
                            Circle()
                                .fill(snapshot.id.primaryColor.opacity(0.18))
                                .blur(radius: 5)
                        }
                    }
                )

                if snapshot.state != .offline {
                    StatusBubblePixelView(
                        state: snapshot.state,
                        frame: frame,
                        pixelSize: preset.bubblePixelSize
                    )
                    .frame(width: 26, height: 24)
                    .offset(x: 8, y: -10)
                }
            }

            HStack(spacing: 3) {
                Circle()
                    .fill(snapshot.state.badgeColor)
                    .frame(width: 4.5, height: 4.5)
                    .shadow(color: (snapshot.state.needsAttention || snapshot.state == .waitingReply) ? snapshot.state.badgeColor : .black.opacity(0.7), radius: 2)

                Text(snapshot.id.shortLabel)
                    .font(.system(size: preset == .large ? 10.5 : 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.95), radius: 1.5, x: 0, y: 1)
            }
            .padding(.horizontal, 4.5)
            .padding(.vertical, 1.5)
            .background(
                Capsule()
                    .fill(Color(hex: "#141824").opacity(isSelected ? 0.92 : ((snapshot.state.needsAttention || snapshot.state == .waitingReply) ? 0.86 : 0.78)))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                (snapshot.state.needsAttention || snapshot.state == .waitingReply)
                                    ? snapshot.state.badgeColor.opacity(0.95)
                                    : (isSelected ? snapshot.id.primaryColor.opacity(0.85) : Color.white.opacity(0.12)),
                                lineWidth: 1
                            )
                    )
            )
        }
        .scaleEffect(isHovered ? 1.07 : 1.0)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .contentShape(Rectangle())
    }
}

struct AgentDetailDrawer: View {
    let snapshot: AgentSnapshot
    let onJump: () -> Void
    let onAck: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Circle()
                    .fill(snapshot.state.badgeColor)
                    .frame(width: 7, height: 7)

                Text(snapshot.id.displayName)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)

                Text(snapshot.state.label)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(snapshot.state.badgeColor.opacity(0.85))
                    )

                Spacer()

                Text(snapshot.elapsedFormatted)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.white.opacity(0.65))

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white.opacity(0.6))
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
            }

            Text(snapshot.taskSummary)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.white.opacity(0.95))
                .lineLimit(2)

            if !snapshot.detailText.isEmpty {
                Text(snapshot.detailText)
                    .font(.system(size: 10.5))
                    .foregroundColor(.white.opacity(0.68))
                    .lineLimit(2)
            }

            if let quota = snapshot.quota {
                QuotaRows(quota: quota)
                    .padding(.vertical, 2)
            }

            if let claimed = snapshot.hubInfo.claimedTaskTitle {
                HStack(spacing: 4) {
                    Text("AI_Hub:")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(snapshot.id.accentColor)
                    Text(claimed)
                        .font(.system(size: 9.5))
                        .foregroundColor(.white.opacity(0.8))
                        .lineLimit(1)
                }
            } else if let logLine = snapshot.hubInfo.latestLogLine {
                HStack(spacing: 4) {
                    Text("Log:")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
                    Text(logLine)
                        .font(.system(size: 9.5))
                        .foregroundColor(.white.opacity(0.72))
                        .lineLimit(1)
                }
            }

            HStack(spacing: 8) {
                Button(action: onJump) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 10))
                        Text(L("跳转窗口", "Open"))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(snapshot.id.primaryColor.opacity(0.88))
                    )
                }
                .buttonStyle(.plain)

                if snapshot.state.needsAttention || snapshot.state == .waitingReply {
                    Button(action: onAck) {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(L("已知晓", "Got it"))
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundColor(.white.opacity(0.92))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(Color.white.opacity(0.16))
                        )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Text(snapshot.sourceLabel)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(.white.opacity(0.45))
            }
            .padding(.top, 2)
        }
        .padding(10)
        .frame(width: 276)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(hex: "#151824").opacity(0.90))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(
                            (snapshot.state.needsAttention || snapshot.state == .waitingReply)
                                ? snapshot.state.badgeColor.opacity(0.85)
                                : snapshot.id.primaryColor.opacity(0.45),
                            lineWidth: 1.2
                        )
                )
        )
        .shadow(color: .black.opacity(0.42), radius: 10, x: 0, y: 4)
    }
}
