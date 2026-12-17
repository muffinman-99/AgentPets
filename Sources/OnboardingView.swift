import SwiftUI

enum QuotaProvider: String, CaseIterable, Identifiable {
    case claude, agy, codex

    var id: String { rawValue }

    init?(agent: AgentID) {
        switch agent {
        case .claudeApp, .claudeCli: self = .claude
        case .agyApp, .agyCli: self = .agy
        case .codex: self = .codex
        default: return nil
        }
    }

    var title: String { self == .codex ? "Codex" : tr("p_\(rawValue)") }

    /// Exactly what turning this on makes the app do.
    var explanation: String { tr("p_\(rawValue)_x") }

    var toolName: String {
        switch self {
        case .claude: return "Claude Code"
        case .agy: return "Antigravity (agy)"
        case .codex: return "Codex"
        }
    }

    private static func hasCLI(_ name: String) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
            .contains { FileManager.default.isExecutableFile(atPath: "\($0)/\(name)") }
    }

    var isAvailable: Bool {
        switch self {
        case .claude: return Self.hasCLI("claude")
        case .agy: return Self.hasCLI("agy")
        case .codex:
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            return FileManager.default.fileExists(atPath: "\(home)/.codex/sessions")
        }
    }

    /// Codex is installed but has not written any session yet: nothing to install.
    var onlyNeedsFirstUse: Bool { self == .codex && !isAvailable && Self.hasCLI("codex") }
}

/// Three steps, one button per choice; commands stay behind "Details".
struct OnboardingView: View {
    @ObservedObject var engine: StatusEngine
    var onOpenStudio: () -> Void
    var onDone: () -> Void

    /// Which copy control was used last; the next-step note stays under it.
    @State private var copied: String?
    @State private var openDetails: Set<String> = []
    @State private var tick = 0
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(tr("ob_help_link")) { copy("all", tr("ob_prompt", ["guide": guidePath])) }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .underline()
                .foregroundColor(Color(hex: "#2563EB"))
            if copied == "all" { nextStep }

            heading(tr("step_pets"))
            filled(tr("ob_choose"), primary: false, action: onOpenStudio)

            heading(tr("step_usage"))
            ForEach(QuotaProvider.allCases) { card($0) }

            heading(tr("step_done"))
            wrapped(tr("ob_hint"), size: 11).foregroundColor(.secondary)
            HStack {
                Spacer()
                filled(tr("done"), primary: true, action: onDone)
            }
        }
        .padding(18)
        .frame(width: 440)
        .onReceive(timer) { _ in
            // A tool installed meanwhile shows up without restarting
            tick += 1
            engine.refreshQuota(minimumAge: 120)
        }
    }

    private var guidePath: String {
        Bundle.main.url(forResource: "SETUP_FOR_AGENTS", withExtension: "md")?.path
            ?? "~/Applications/AgentPets.app/Contents/Resources/SETUP_FOR_AGENTS.md"
    }

    private func copy(_ key: String, _ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = key
    }

    private var nextStep: some View {
        wrapped("✓ " + tr("copy_next"), size: 11).foregroundColor(Color(hex: "#15803D"))
    }

    private func wrapped(_ text: String, size: CGFloat) -> some View {
        Text(text).font(.system(size: size)).fixedSize(horizontal: false, vertical: true)
    }

    private func heading(_ text: String) -> some View {
        wrapped(text, size: 13.5).bold().padding(.top, 6)
    }

    private func filled(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: primary ? .semibold : .regular))
                .foregroundColor(primary ? .white : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(primary ? Color(hex: "#2563EB") : Color.primary.opacity(0.1)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func usage(_ provider: QuotaProvider) -> String {
        (engine.quotaInfo(for: provider)?.rows ?? [])
            .filter { $0.group == nil }
            .map { "\($0.displayLabel) \(tr("src_used", ["n": Int($0.percent.rounded())]))" }
            .joined(separator: "   ")
    }

    private func card(_ provider: QuotaProvider) -> some View {
        let enabled = engine.quotaProviders.contains(provider.rawValue)
        let open = openDetails.contains(provider.rawValue)
        _ = tick  // availability and numbers are re-read on every tick
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(provider.title).font(.system(size: 12, weight: .bold))
                if enabled {
                    Text("✓ " + tr("src_on")).font(.system(size: 11)).foregroundColor(Color(hex: "#15803D"))
                }
                Spacer()
                if enabled {
                    filled(tr("src_turn_off"), primary: false) { engine.setQuotaProvider(provider, enabled: false) }
                } else if provider.isAvailable {
                    filled(tr("src_turn_on"), primary: true) { engine.setQuotaProvider(provider, enabled: true) }
                }
            }
            if enabled {
                let numbers = usage(provider)
                let note = engine.quotaInfo(for: provider)?.note.map(translated)
                wrapped(numbers.isEmpty ? note ?? tr(provider == .codex ? "src_codex_wait" : "src_reading") : numbers, size: 11)
            } else if provider.isAvailable {
                wrapped(tr(provider == .codex ? "src_line_codex" : "src_line"), size: 11)
            } else if provider.onlyNeedsFirstUse {
                wrapped(tr("src_codex_wait"), size: 11)
            } else {
                wrapped(tr("src_need"), size: 11).foregroundColor(Color(hex: "#B45309"))
                filled(tr("src_install"), primary: true) {
                    copy(provider.rawValue, tr("src_prompt", ["tool": provider.toolName]))
                }
                wrapped(tr("src_install_note"), size: 10.5).foregroundColor(.secondary)
                if copied == provider.rawValue { nextStep }
            }
            Button((open ? "▾ " : "▸ ") + tr("details")) { openDetails.formSymmetricDifference([provider.rawValue]) }
                .buttonStyle(.plain)
                .font(.system(size: 10.5))
                .foregroundColor(Color(hex: "#2563EB"))
            if open { wrapped(provider.explanation, size: 10.5).foregroundColor(.secondary) }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.18)))
    }
}
