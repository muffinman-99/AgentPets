import SwiftUI


enum QuotaProvider: String, CaseIterable, Identifiable {
    case claude, agy, codex

    var id: String { rawValue }

    var title: String {
        switch self {
        case .claude: return L("Claude（App 与 CLI）", "Claude (app and CLI)")
        case .agy: return L("Antigravity（App 与 CLI）", "Antigravity (app and CLI)")
        case .codex: return "Codex"
        }
    }

    /// Exactly what turning this on makes the app do.
    var explanation: String {
        switch self {
        case .claude: return L("运行 claude -p \"/usage\"。Claude Code 用你已登录的账号联网查询。", "Runs claude -p \"/usage\". Claude Code asks online with your signed-in account.")
        case .agy: return L("运行 agy -p \"/usage\"。Antigravity CLI 用你已登录的账号联网查询。", "Runs agy -p \"/usage\". Antigravity CLI asks online with your signed-in account.")
        case .codex: return L("不联网。扫描本机 ~/.codex/sessions 会话日志，只取其中的额度字段。", "Offline. Scans session logs in ~/.codex/sessions and keeps only the quota numbers.")
        }
    }

    var cliName: String? {
        switch self {
        case .claude: return "claude"
        case .agy: return "agy"
        case .codex: return nil
        }
    }

    var isAvailable: Bool {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        guard let cli = cliName else { return fm.fileExists(atPath: "\(home)/.codex/sessions") }
        return ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
            .contains { fm.isExecutableFile(atPath: "\($0)/\(cli)") }
    }
}

struct OnboardingView: View {
    @ObservedObject var engine: StatusEngine
    var onOpenStudio: () -> Void
    var onDone: () -> Void

    @State private var copied = false
    @State private var showManual = false

    /// What the user pastes into their own AI agent; the guide does the talking from there.
    private var agentPrompt: String {
        let guide = Bundle.main.url(forResource: "SETUP_FOR_AGENTS", withExtension: "md")?.path
            ?? "~/Applications/AgentPets.app/Contents/Resources/SETUP_FOR_AGENTS.md"
        return L("请阅读这个文件：\(guide) 。我刚装好 AgentPets，请按里面的说明帮我检查和设置，一步一步告诉我在做什么，需要我决定的先问我。",
                 "Please read this file: \(guide) . I just installed AgentPets. Follow it to check and set things up, tell me what you are doing at each step, and ask me before deciding anything.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("✦ 让你的 AI 帮你设置", "✦ Let your AI set it up"))
                .font(.system(size: 18, weight: .bold))
            Text(L("点下面的按钮，再粘贴给任意一个 AI 助手（Claude、Antigravity、Codex…）。", "Press the button, then paste into any AI assistant (Claude, Antigravity, Codex…)."))
                .font(.system(size: 12.5))
                .fixedSize(horizontal: false, vertical: true)

            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(agentPrompt, forType: .string)
                copied = true
            } label: {
                Text(copied ? L("✓ 已复制，去粘贴给你的 AI", "✓ Copied. Now paste it to your AI") : L("复制给我的 AI", "Copy for my AI"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: copied ? "#15803D" : "#2563EB")))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            DisclosureGroup(L("我想自己设置", "I'll set it up myself"), isExpanded: $showManual) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("额度显示，默认全部关闭：", "Usage limits, all off by default:"))
                        .font(.system(size: 11.5, weight: .semibold))
                    ForEach(QuotaProvider.allCases) { provider in
                        Toggle(isOn: Binding(
                            get: { engine.quotaProviders.contains(provider.rawValue) },
                            set: { engine.setQuotaProvider(provider, enabled: $0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(provider.title + (provider.isAvailable ? "" : L("　（本机未检测到）", " (not found on this Mac)")))
                                    .font(.system(size: 12, weight: .semibold))
                                Text(provider.explanation)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .disabled(!provider.isAvailable)
                    }
                    Button(L("选择显示哪些小精灵…", "Choose which pets to show…"), action: onOpenStudio)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
            }
            .font(.system(size: 12))

            HStack {
                Text(L("悬停看状态 · 单击详情 · 双击跳转 · 拖动换位置", "Hover: status · Click: details · Double-click: jump · Drag: move"))
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                Spacer()
                Button(L("关闭", "Close"), action: onDone)
            }
        }
        .padding(18)
        .frame(width: 420)
    }
}
