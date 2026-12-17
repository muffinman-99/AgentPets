import SwiftUI

struct PetStudioView: View {
    @ObservedObject var engine: StatusEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("✦ AgentPets 精灵与饰品工坊", "✦ AgentPets pet workshop"))
                        .font(.system(size: 15, weight: .bold))
                    Text(L("勾选想在桌面显示的 Agent，并为每只小精灵搭配饰品和配色", "Pick which agents to show, then give each pet an accessory and colour"))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Picker(L("尺寸", "Size"), selection: $engine.sizePreset) {
                    ForEach(PetSizePreset.allCases, id: \.self) { size in
                        Text(size.displayName).tag(size)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: isChinese ? 132 : 190)
            }

            Divider()

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(AgentID.allCases) { agent in
                        let custom = engine.customization(for: agent)
                        HStack(spacing: 12) {
                            Toggle("", isOn: Binding(
                                get: { custom.enabled },
                                set: { val in engine.updateCustomization(for: agent) { $0.enabled = val } }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)

                            PixelSpriteView(
                                agent: agent,
                                state: custom.enabled ? .working : .offline,
                                frame: engine.animFrame,
                                pixelSize: 2.0,
                                accessory: custom.accessory,
                                colorTint: custom.colorTint
                            )
                            .frame(width: 36, height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.black.opacity(0.22))
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(agent.displayName)
                                    .font(.system(size: 12.5, weight: .semibold))
                                Text(agent.isCLI ? "CLI · \(agent.shortLabel)" : "Desktop App · \(agent.shortLabel)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            .frame(width: 128, alignment: .leading)

                            Picker(L("饰品", "Accessory"), selection: Binding(
                                get: { custom.accessory },
                                set: { val in engine.updateCustomization(for: agent) { $0.accessory = val } }
                            )) {
                                ForEach(PetAccessory.allCases) { acc in
                                    Text(acc.displayName).tag(acc)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 126)

                            Picker(L("配色", "Colour"), selection: Binding(
                                get: { custom.colorTint },
                                set: { val in engine.updateCustomization(for: agent) { $0.colorTint = val } }
                            )) {
                                ForEach(PetColorTint.allCases) { tint in
                                    Text(tint.displayName).tag(tint)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 96)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.primary.opacity(custom.enabled ? 0.05 : 0.02))
                        )
                    }
                }
            }
            .frame(height: 360)

            Divider()

            HStack {
                Button(L("重新自动检测本机 Agent", "Detect agents again")) {
                    engine.redetectInstalledAgents()
                }
                Button(L("恢复默认饰品与配色", "Reset looks")) {
                    engine.resetAccessories()
                }
                Spacer()
                Text("v1.0 · MIT Open Source")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(width: 520)
    }
}
