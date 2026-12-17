import Foundation
import SwiftUI

enum PetSizePreset: String, CaseIterable, Codable {
    case small = "小"
    case medium = "中"
    case large = "大"

    var displayName: String {
        switch self {
        case .small: return L("小", "Small")
        case .medium: return L("中", "Medium")
        case .large: return L("大", "Large")
        }
    }

    var pixelSize: CGFloat {
        switch self {
        case .small: return 2.0
        case .medium: return 2.35
        case .large: return 2.85
        }
    }

    var spriteFrame: CGFloat {
        switch self {
        case .small: return 38
        case .medium: return 44
        case .large: return 52
        }
    }

    var slotSpacing: CGFloat {
        switch self {
        case .small: return 6
        case .medium: return 8
        case .large: return 10
        }
    }

    var slotWidthEstimate: CGFloat {
        switch self {
        case .small: return 50
        case .medium: return 58
        case .large: return 68
        }
    }

    var collapsedHeight: CGFloat {
        switch self {
        case .small: return 84
        case .medium: return 92
        case .large: return 104
        }
    }

    var expandedHeight: CGFloat {
        collapsedHeight + 148
    }

    var bubblePixelSize: CGFloat {
        switch self {
        case .small: return 1.65
        case .medium: return 1.85
        case .large: return 2.15
        }
    }
}

enum PetAccessory: String, CaseIterable, Identifiable, Codable {
    case none = "none"
    case crown = "crown"
    case headphones = "headphones"
    case sprout = "sprout"
    case bow = "bow"
    case shades = "shades"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return L("无饰品", "None")
        case .crown: return L("像素小皇冠", "Crown")
        case .headphones: return L("头戴耳机", "Headphones")
        case .sprout: return L("头顶小嫩芽", "Sprout")
        case .bow: return L("可爱蝴蝶结", "Bow")
        case .shades: return L("酷酷墨镜", "Shades")
        }
    }
}

enum PetColorTint: String, CaseIterable, Identifiable, Codable {
    case original = "original"
    case coral = "coral"
    case mint = "mint"
    case sky = "sky"
    case violet = "violet"
    case gold = "gold"
    case sakura = "sakura"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .original: return L("默认原色", "Original")
        case .coral: return L("珊瑚橘", "Coral")
        case .mint: return L("薄荷绿", "Mint")
        case .sky: return L("晴空蓝", "Sky")
        case .violet: return L("星夜紫", "Violet")
        case .gold: return L("柠檬金", "Gold")
        case .sakura: return L("樱花粉", "Sakura")
        }
    }

    var swatchHex: String {
        switch self {
        case .original: return "#94A3B8"
        case .coral: return "#F27149"
        case .mint: return "#45D993"
        case .sky: return "#38BDF8"
        case .violet: return "#8B5CF6"
        case .gold: return "#FBBF24"
        case .sakura: return "#F472B6"
        }
    }
}

struct PetCustomization: Codable, Equatable {
    var enabled: Bool
    var accessory: PetAccessory
    var colorTint: PetColorTint
}

enum AgentID: String, CaseIterable, Identifiable, Codable {
    case claudeApp = "claude_app"
    case claudeCli = "claude_cli"
    case codex = "codex"
    case agyApp = "agy_app"
    case agyCli = "agy_cli"
    case gemini = "gemini"
    case muse = "muse"
    case cursor = "cursor"
    case windsurf = "windsurf"
    case opencode = "opencode"
    case aider = "aider"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .claudeApp: return "Claude"
        case .claudeCli: return "CC>_"
        case .codex: return "Codex"
        case .agyApp: return "AGY"
        case .agyCli: return "AGY>_"
        case .gemini: return "Gemini"
        case .muse: return "Muse"
        case .cursor: return "Cursor"
        case .windsurf: return "Surf"
        case .opencode: return "OpenC"
        case .aider: return "Aider"
        }
    }

    var displayName: String {
        switch self {
        case .claudeApp: return "Claude App"
        case .claudeCli: return "Claude CLI"
        case .codex: return "Codex"
        case .agyApp: return "Antigravity App"
        case .agyCli: return "Antigravity CLI"
        case .gemini: return "Gemini CLI"
        case .muse: return "Muse"
        case .cursor: return "Cursor"
        case .windsurf: return "Windsurf"
        case .opencode: return "OpenCode"
        case .aider: return "Aider"
        }
    }

    var isCLI: Bool {
        switch self {
        case .claudeCli, .codex, .agyCli, .gemini, .opencode, .aider:
            return true
        case .claudeApp, .agyApp, .muse, .cursor, .windsurf:
            return false
        }
    }

    var defaultAccessory: PetAccessory {
        .none
    }

    var hasBuiltInCLIVisor: Bool {
        self == .claudeCli || self == .agyCli
    }

    var hubKey: String {
        switch self {
        case .claudeApp, .claudeCli: return "claude"
        case .codex: return "codex"
        case .agyApp, .agyCli, .gemini: return "gemini"
        case .muse: return "muse"
        default: return rawValue
        }
    }

    var primaryHex: String {
        switch self {
        case .claudeApp, .claudeCli: return "#F0835A"
        case .codex: return "#4AD295"
        case .agyApp, .agyCli: return "#4285F4"
        case .gemini: return "#7375FF"
        case .muse: return "#0A84FF"
        case .cursor: return "#94A3B8"
        case .windsurf: return "#06B6D4"
        case .opencode: return "#818CF8"
        case .aider: return "#22C55E"
        }
    }

    var accentHex: String {
        switch self {
        case .claudeApp, .claudeCli: return "#FFD166"
        case .codex: return "#A0F0D0"
        case .agyApp, .agyCli: return "#34A853"
        case .gemini: return "#B8D8FF"
        case .muse: return "#5AC8FA"
        case .cursor: return "#E2E8F0"
        case .windsurf: return "#67E8F9"
        case .opencode: return "#C7D2FE"
        case .aider: return "#86EFAC"
        }
    }

    var primaryColor: Color { Color(hex: primaryHex) }
    var accentColor: Color { Color(hex: accentHex) }
}

enum AgentWorkState: String, Codable, Equatable {
    case working
    case thinking
    case approval
    case stuck
    case waitingReply = "waiting_reply"
    case idle
    case offline

    var label: String {
        switch self {
        case .working: return L("干活中", "Working")
        case .thinking: return L("思考中", "Thinking")
        case .approval: return L("求审批!", "Approve!")
        case .stuck: return L("卡住了", "Stuck")
        case .waitingReply: return L("等你回复", "Your turn")
        case .idle: return L("摸鱼中", "Idle")
        case .offline: return L("休眠中", "Asleep")
        }
    }

    var badgeColor: Color {
        switch self {
        case .working: return Color(hex: "#4ADE80")
        case .thinking: return Color(hex: "#60A5FA")
        case .approval: return Color(hex: "#FF5C77")
        case .stuck: return Color(hex: "#FBBF24")
        case .waitingReply: return Color(hex: "#22D3EE")
        case .idle: return Color(hex: "#94A3B8")
        case .offline: return Color(hex: "#475569")
        }
    }

    var needsAttention: Bool {
        self == .approval || self == .stuck
    }
}

struct HookSessionEntry: Codable {
    var state: String
    var task: String?
    var detail: String?
    var appName: String?
    var pid: Int32?
    var updatedAt: TimeInterval
    /// Antigravity only: a run_command was announced and has not reported back yet
    var pendingCommand: Bool?
}

struct HookStatusPayload: Codable {
    var agent: String
    var state: String
    var task: String?
    var detail: String?
    var appName: String?
    var pid: Int32?
    var updatedAt: TimeInterval
    var sessionCount: Int?
    var sessions: [String: HookSessionEntry]?
}

struct AIHubAgentInfo {
    var claimedTaskTitle: String?
    var claimedTaskPath: String?
    var claimedAt: Date?
    var isClaimExpired: Bool = false
    var latestLogLine: String?
}

struct QuotaWindow: Codable, Equatable {
    var group: String?
    var label: String
    /// Used percentage, 0–100.
    var percent: Double
    var resetsAt: TimeInterval?
    var resetText: String?

    /// Quota files store Chinese period labels; translate them for display.
    var displayLabel: String {
        isChinese ? label : label.replacingOccurrences(of: "周", with: "Week").replacingOccurrences(of: "月", with: "Month")
    }

    var resetDisplay: String {
        guard let resetsAt else { return resetText ?? "" }
        let mins = Int(resetsAt - Date().timeIntervalSince1970) / 60
        if mins <= 0 { return L("已重置", "reset") }
        if mins < 60 { return "\(mins)m" }
        if mins < 1440 { return "\(mins / 60)h \(mins % 60)m" }
        return "\(mins / 1440)d \(mins % 1440 / 60)h"
    }
}

struct QuotaInfo: Codable, Equatable {
    var windows: [QuotaWindow]?
    var note: String?
    var updatedAt: TimeInterval?
    // Fields written by the manual `--quota` command
    var fiveHourPercent: Double?
    var fiveHourReset: String?
    var weeklyPercent: Double?
    var weeklyReset: String?

    var rows: [QuotaWindow] {
        // A window that has already reset says nothing about current usage
        if let windows { return windows.filter { ($0.resetsAt ?? .infinity) > Date().timeIntervalSince1970 } }
        var out: [QuotaWindow] = []
        if let p = fiveHourPercent { out.append(QuotaWindow(label: "5h", percent: p, resetText: fiveHourReset)) }
        if let p = weeklyPercent { out.append(QuotaWindow(label: "周", percent: p, resetText: weeklyReset)) }
        return out
    }

    var ageDisplay: String {
        guard let updatedAt else { return "" }
        let date = Date(timeIntervalSince1970: updatedAt)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: isChinese ? "zh_CN" : "en_US")
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : L("M月d日 HH:mm", "MMM d HH:mm")
        return L("更新于 \(formatter.string(from: date))（\(relativeAge(since: updatedAt))）", "Updated \(formatter.string(from: date)) (\(relativeAge(since: updatedAt)))")
    }

    /// Older than a day: pushed or manual numbers that nobody has refreshed lately.
    var isStale: Bool {
        guard let updatedAt else { return false }
        return Date().timeIntervalSince1970 - updatedAt > 86400
    }

    private func relativeAge(since updatedAt: TimeInterval) -> String {
        let mins = Int(Date().timeIntervalSince1970 - updatedAt) / 60
        if mins < 1 { return L("刚刚", "just now") }
        if mins < 60 { return L("\(mins) 分钟前", "\(mins) min ago") }
        if mins < 1440 { return L("\(mins / 60) 小时前", "\(mins / 60) h ago") }
        return L("\(mins / 1440) 天前", "\(mins / 1440) d ago")
    }
}

struct AgentSnapshot: Identifiable {
    let id: AgentID
    var state: AgentWorkState
    var taskSummary: String
    var detailText: String
    var stateSince: Date
    var lastUpdated: Date
    var sourceLabel: String
    var preferredAppName: String?
    var hubInfo: AIHubAgentInfo
    var quota: QuotaInfo?
    var isProcessRunning: Bool

    var elapsedFormatted: String {
        let sec = max(0, Int(Date().timeIntervalSince(stateSince)))
        if sec < 60 { return "\(sec)s" }
        let min = sec / 60
        let rem = sec % 60
        if min < 60 { return "\(min)m \(rem)s" }
        let hr = min / 60
        return "\(hr)h \(min % 60)m"
    }
}

enum DeskWindowMode: String, CaseIterable {
    case floating = "悬浮置顶"
    case desktop = "贴在桌面"
}

enum DeskBackgroundStyle: String, CaseIterable {
    case transparent = "无背景（透明悬浮）"
    case frosted = "毛玻璃半透明底"
    case darkCard = "深色胶囊底"

    var displayName: String {
        switch self {
        case .transparent: return L("透明", "Clear")
        case .frosted: return L("毛玻璃", "Frosted")
        case .darkCard: return L("深色", "Dark")
        }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (255, 255, 255)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}
