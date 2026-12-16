import Foundation
import SwiftUI

enum PetSizePreset: String, CaseIterable, Codable {
    case small = "小"
    case medium = "中"
    case large = "大"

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
        case .none: return "无饰品"
        case .crown: return "像素小皇冠"
        case .headphones: return "头戴耳机"
        case .sprout: return "头顶小嫩芽"
        case .bow: return "可爱蝴蝶结"
        case .shades: return "酷酷墨镜"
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
        case .original: return "默认原色"
        case .coral: return "珊瑚橘"
        case .mint: return "薄荷绿"
        case .sky: return "晴空蓝"
        case .violet: return "星夜紫"
        case .gold: return "柠檬金"
        case .sakura: return "樱花粉"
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
        case .working: return "干活中"
        case .thinking: return "思考中"
        case .approval: return "求审批!"
        case .stuck: return "卡住了"
        case .waitingReply: return "等你回复"
        case .idle: return "摸鱼中"
        case .offline: return "休眠中"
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

struct QuotaInfo: Codable, Equatable {
    var fiveHourPercent: Double?
    var fiveHourReset: String?
    var weeklyPercent: Double?
    var weeklyReset: String?
    var updatedAt: TimeInterval?

    var hasAnyValue: Bool {
        fiveHourPercent != nil || weeklyPercent != nil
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
