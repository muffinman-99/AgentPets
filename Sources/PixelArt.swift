import SwiftUI

struct PixelSpriteView: View {
    let agent: AgentID
    let state: AgentWorkState
    let frame: Int
    let pixelSize: CGFloat
    var accessory: PetAccessory = .none
    var colorTint: PetColorTint = .original

    var body: some View {
        Canvas { context, size in
            let baseGrid = SpriteLibrary.grid(for: agent, state: state, frame: frame)
            let sleepy = (state == .idle || state == .offline)
            let withVisor = agent.hasBuiltInCLIVisor ? SpriteLibrary.applyBuiltInCLIVisor(to: baseGrid, sleepy: sleepy) : baseGrid
            let grid = SpriteLibrary.applyAccessory(accessory, to: withVisor, sleepy: sleepy)
            let palette = SpriteLibrary.palette(for: agent, tint: colorTint)
            let rows = grid.count
            let cols = grid.first?.count ?? 16

            let totalW = CGFloat(cols) * pixelSize
            let totalH = CGFloat(rows) * pixelSize
            let originX = floor((size.width - totalW) / 2.0)
            let originY = floor(size.height - totalH)

            // Subtle dark pixel shadow under feet
            let shadowW = pixelSize * 10
            let shadowH = pixelSize * 1.5
            let shadowRect = CGRect(
                x: floor((size.width - shadowW) / 2.0),
                y: floor(size.height - pixelSize * 1.4),
                width: shadowW,
                height: shadowH
            )
            context.fill(Path(roundedRect: shadowRect, cornerRadius: shadowH / 2), with: .color(.black.opacity(0.32)))

            // Only active states animate; idle & offline stay completely still
            var dx: CGFloat = 0
            var dy: CGFloat = 0
            switch state {
            case .working:
                dy = (frame % 2 == 0) ? 0 : -pixelSize
            case .thinking:
                dy = (frame % 4 < 2) ? 0 : -pixelSize * 0.5
            case .approval:
                dy = (frame % 2 == 0) ? -pixelSize * 1.6 : 0
            case .stuck:
                dx = (frame % 2 == 0) ? -pixelSize * 0.5 : pixelSize * 0.5
            case .waitingReply:
                dy = (frame % 4 == 0 || frame % 4 == 1) ? -pixelSize * 0.8 : 0
            case .idle, .offline:
                dx = 0
                dy = 0
            }

            for (r, row) in grid.enumerated() {
                for (c, ch) in row.enumerated() {
                    guard let color = palette[ch] else { continue }
                    let rect = CGRect(
                        x: originX + CGFloat(c) * pixelSize + dx,
                        y: originY + CGFloat(r) * pixelSize + dy - pixelSize * 0.8,
                        width: pixelSize + 0.15,
                        height: pixelSize + 0.15
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        // Solid opaque grayscale for offline pets so underlying text never bleeds through
        .saturation(state == .offline ? 0.08 : 1.0)
        .brightness(state == .offline ? -0.06 : 0.0)
        .contrast(state == .offline ? 0.90 : 1.0)
    }
}

struct StatusBubblePixelView: View {
    let state: AgentWorkState
    let frame: Int
    let pixelSize: CGFloat

    var body: some View {
        Canvas { context, size in
            guard let (grid, palette) = SpriteLibrary.statusIcon(for: state, frame: frame) else { return }
            let rows = grid.count
            let cols = grid.first?.count ?? 8
            let totalW = CGFloat(cols) * pixelSize
            let totalH = CGFloat(rows) * pixelSize
            let originX = floor((size.width - totalW) / 2.0)
            let bob: CGFloat = (frame % 2 == 0) ? 0 : pixelSize * 0.8
            let originY = floor((size.height - totalH) / 2.0) + bob

            for (r, row) in grid.enumerated() {
                for (c, ch) in row.enumerated() {
                    guard let color = palette[ch] else { continue }
                    let rect = CGRect(
                        x: originX + CGFloat(c) * pixelSize,
                        y: originY + CGFloat(r) * pixelSize,
                        width: pixelSize + 0.15,
                        height: pixelSize + 0.15
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .shadow(color: .black.opacity(0.45), radius: 1.2, x: 0, y: 1)
    }
}

enum SpriteLibrary {
    static func palette(for agent: AgentID, tint: PetColorTint = .original) -> [Character: Color] {
        var base = basePalette(for: agent)
        // Shared accessory colors
        base["V"] = Color(hex: "#1E293B") // dark visor / shades
        base["T"] = Color(hex: "#4ADE80") // terminal visor glow
        base["K"] = Color(hex: "#FACC15") // crown gold
        base["J"] = Color(hex: "#F43F5E") // crown jewel / bow red-pink
        base["P"] = Color(hex: "#22C55E") // sprout leaf green
        base["H"] = Color(hex: "#334155") // headphone band
        base["U"] = Color(hex: "#F472B6") // headphone / bow pink accent

        if tint != .original {
            let override: (m: String, l: String, d: String, o: String)
            switch tint {
            case .coral:  override = ("#F27149", "#FFA67A", "#C84B2B", "#8F2E1A")
            case .mint:   override = ("#45D993", "#9AF7C9", "#249963", "#186E47")
            case .sky:    override = ("#0A84FF", "#5AC8FA", "#0055D4", "#003B99")
            case .violet: override = ("#8B5CF6", "#C4B5FD", "#6D28D9", "#4C1D95")
            case .gold:   override = ("#F59E0B", "#FDE68A", "#B45309", "#78350F")
            case .sakura: override = ("#EC4899", "#FBCFE8", "#BE185D", "#831843")
            case .original: override = ("#94A3B8", "#CBD5E1", "#64748B", "#334155")
            }
            base["M"] = Color(hex: override.m)
            base["L"] = Color(hex: override.l)
            base["D"] = Color(hex: override.d)
            base["O"] = Color(hex: override.o)
        }
        return base
    }

    private static func basePalette(for agent: AgentID) -> [Character: Color] {
        switch agent {
        case .claudeApp, .claudeCli:
            return [
                "M": Color(hex: "#F27149"), "L": Color(hex: "#FFA67A"),
                "D": Color(hex: "#C84B2B"), "O": Color(hex: "#8F2E1A"),
                "E": Color(hex: "#261619"), "C": Color(hex: "#FF526B"),
                "S": Color(hex: "#4ADE80"), "W": Color(hex: "#FFFFFF")
            ]
        case .codex:
            return [
                "M": Color(hex: "#45D993"), "L": Color(hex: "#9AF7C9"),
                "D": Color(hex: "#249963"), "O": Color(hex: "#186E47"),
                "E": Color(hex: "#152E24"), "C": Color(hex: "#7FFFD4"),
                "S": Color(hex: "#FFFFFF"), "W": Color(hex: "#FFFFFF")
            ]
        case .agyApp, .agyCli:
            return [
                "R": Color(hex: "#FF5252"), "Y": Color(hex: "#FFB300"),
                "G": Color(hex: "#34A853"), "M": Color(hex: "#4285F4"),
                "L": Color(hex: "#7CC4FF"), "D": Color(hex: "#1D5FD6"),
                "O": Color(hex: "#174299"), "E": Color(hex: "#0F172A"),
                "C": Color(hex: "#FF7EB6"), "W": Color(hex: "#FFFFFF")
            ]
        case .gemini:
            return [
                "M": Color(hex: "#7375FF"), "L": Color(hex: "#BFC7FF"),
                "D": Color(hex: "#4D4EC4"), "O": Color(hex: "#32338C"),
                "E": Color(hex: "#17183B"), "C": Color(hex: "#A5B4FC"),
                "S": Color(hex: "#FDE047"), "W": Color(hex: "#FFFFFF")
            ]
        case .muse:
            return [
                "M": Color(hex: "#0A84FF"), "L": Color(hex: "#5AC8FA"),
                "D": Color(hex: "#0055D4"), "O": Color(hex: "#003B99"),
                "E": Color(hex: "#0B1B3B"), "C": Color(hex: "#FF7EB6"),
                "S": Color(hex: "#7DD3FC"), "W": Color(hex: "#FFFFFF")
            ]
        case .cursor:
            return [
                "M": Color(hex: "#CBD5E1"), "L": Color(hex: "#F8FAFC"),
                "D": Color(hex: "#64748B"), "O": Color(hex: "#334155"),
                "E": Color(hex: "#0F172A"), "C": Color(hex: "#38BDF8"),
                "S": Color(hex: "#FFFFFF"), "W": Color(hex: "#FFFFFF")
            ]
        case .windsurf:
            return [
                "M": Color(hex: "#06B6D4"), "L": Color(hex: "#67E8F9"),
                "D": Color(hex: "#0E7490"), "O": Color(hex: "#155E75"),
                "E": Color(hex: "#083344"), "C": Color(hex: "#F472B6"),
                "S": Color(hex: "#A5F3FC"), "W": Color(hex: "#FFFFFF")
            ]
        case .opencode:
            return [
                "M": Color(hex: "#6366F1"), "L": Color(hex: "#A5B4FC"),
                "D": Color(hex: "#4338CA"), "O": Color(hex: "#312E81"),
                "E": Color(hex: "#0F172A"), "C": Color(hex: "#34D399"),
                "S": Color(hex: "#C7D2FE"), "W": Color(hex: "#FFFFFF")
            ]
        case .aider:
            return [
                "M": Color(hex: "#22C55E"), "L": Color(hex: "#86EFAC"),
                "D": Color(hex: "#15803D"), "O": Color(hex: "#166534"),
                "E": Color(hex: "#052E16"), "C": Color(hex: "#FDE047"),
                "S": Color(hex: "#BBF7D0"), "W": Color(hex: "#FFFFFF")
            ]
        }
    }

    static func grid(for agent: AgentID, state: AgentWorkState, frame: Int) -> [String] {
        let sleepy = (state == .idle || state == .offline)
        let excited = (state == .approval || state == .working || state == .waitingReply)
        let step = sleepy ? false : (frame % 2 == 1)

        switch agent {
        case .claudeApp, .claudeCli:
            return claudeGrid(sleepy: sleepy, step: step, showSparkles: state == .working)
        case .codex:
            return codexGrid(sleepy: sleepy, step: step)
        case .agyApp, .agyCli:
            return agyGrid(sleepy: sleepy, excited: excited, step: step)
        case .gemini:
            return geminiGrid(sleepy: sleepy, excited: excited, step: step)
        case .muse:
            return museGrid(sleepy: sleepy, excited: excited, step: step)
        case .cursor:
            return cursorGrid(sleepy: sleepy, step: step)
        case .windsurf:
            return windsurfGrid(sleepy: sleepy, step: step)
        case .opencode:
            return opencodeGrid(sleepy: sleepy, step: step)
        case .aider:
            return aiderGrid(sleepy: sleepy, step: step)
        }
    }

    // Built-in CLI terminal visor for Claude CLI & Antigravity CLI
    static func applyBuiltInCLIVisor(to grid: [String], sleepy: Bool) -> [String] {
        var chars = grid.map { Array($0) }
        guard chars.count == 16 else { return grid }
        for c in 3...12 { chars[7][c] = "V"; chars[8][c] = "V" }
        if !sleepy {
            chars[8][4] = "T"; chars[8][5] = "T"
            chars[8][10] = "T"; chars[8][11] = "T"
        }
        return chars.map { String($0) }
    }

    // Overlays a chosen pixel accessory cleanly onto any 16x16 sprite
    static func applyAccessory(_ accessory: PetAccessory, to grid: [String], sleepy: Bool) -> [String] {
        guard accessory != .none else { return grid }
        var chars = grid.map { Array($0) }
        guard chars.count == 16 else { return grid }

        func put(_ r: Int, _ c: Int, _ ch: Character) {
            guard r >= 0, r < 16, c >= 0, c < 16 else { return }
            chars[r][c] = ch
        }

        switch accessory {
        case .none:
            break
        case .shades:
            // Cool pixel sunglasses across rows 7-8
            for c in 2...13 { put(7, c, "V") }
            for c in 3...6 { put(8, c, "V") }
            for c in 9...12 { put(8, c, "V") }
            put(7, 4, "W"); put(7, 10, "W")
        case .crown:
            // Cute 3-point golden pixel crown on top (rows 0-2)
            put(0, 5, "K"); put(0, 8, "K"); put(0, 11, "K")
            for c in 5...11 { put(1, c, "K") }
            for c in 5...11 { put(2, c, "K") }
            put(1, 8, "J")
        case .sprout:
            // Cute little green pixel leaf sprout on top
            put(0, 6, "P"); put(0, 7, "P"); put(0, 9, "P"); put(0, 10, "P")
            put(1, 7, "P"); put(1, 8, "P"); put(1, 9, "P")
            put(2, 8, "P")
        case .bow:
            // Cute pink pixel bow on top-right
            put(1, 9, "J"); put(1, 10, "U"); put(1, 12, "U"); put(1, 13, "J")
            put(2, 10, "J"); put(2, 11, "U"); put(2, 12, "J")
            put(3, 9, "J"); put(3, 13, "J")
        case .headphones:
            // Cozy pixel headphones around head
            for c in 4...11 { put(2, c, "H") }
            for r in 3...9 { put(r, 2, "H"); put(r, 13, "H") }
            for r in 6...9 { put(r, 1, "U"); put(r, 14, "U") }
        }

        return chars.map { String($0) }
    }

    // 1. Claude: Warm coral starburst
    private static func claudeGrid(sleepy: Bool, step: Bool, showSparkles: Bool) -> [String] {
        let s1 = showSparkles && !step ? "S" : "."
        let s2 = showSparkles && step ? "S" : "."
        let eyesTop = sleepy ? "DDMMMMMMMMMMMMDD" : "DDMMMEEMMMMEEMDD"
        let eyesMid = sleepy ? ".DMMEEMMMMEEMMD." : ".DMMMEEMMMMEEMD."
        let feetA = step ? "...DD....DD....." : "....DD....DD...."
        let feetB = step ? "...OO....OO....." : "....OO....OO...."

        return [
            "......\(s1)LL\(s2)......",
            ".......LM.......",
            "..L...LMM...L...",
            "..LM.LLMMM.ML...",
            "...LMMMMMMML....",
            ".LLMMMMMMMMMLL..",
            "\(s2)LMMMMMMMMMMML\(s1)",
            eyesTop,
            eyesMid,
            ".DMMCCMMMMCCMMD.",
            "..DMMMMMMMMMMD..",
            "...DMMMMMMMMD...",
            "..DDMMDDDDMMDD..",
            "...DD......DD...",
            feetA,
            feetB
        ]
    }

    // 2. Codex: Mint geometric hex-knot
    private static func codexGrid(sleepy: Bool, step: Bool) -> [String] {
        let eyeRow1 = sleepy ? ".DLMMMMMMMMMMLD." : ".DLMMEEMMMMEEMD."
        let eyeRow2 = ".DLMMEEMMMMEEMD."
        let feet1 = step ? "...DD......DD..." : "....DD....DD...."
        let feet2 = step ? "...OO......OO..." : "....OO....OO...."

        return [
            "................",
            "....LLLLLLLL....",
            "..LLMMMMMMMMLL..",
            ".LMMDDDDDDDDMML.",
            ".LMDDLLLLLLDDML.",
            "DLMDLLMMMMLLDMLD",
            "DLMDLMMMMMMLDMLD",
            eyeRow1,
            eyeRow2,
            "DLMDMMMMMMMMDMLD",
            "DLMDLLMMMMLLDMLD",
            ".LMDDLLLLLLDDML.",
            ".DMMDDDDDDDDMMD.",
            "..DDMMMMMMMMDD..",
            feet1,
            feet2
        ]
    }

    // 3. Antigravity: Rainbow floating arched "A"
    private static func agyGrid(sleepy: Bool, excited: Bool, step: Bool) -> [String] {
        let eyeRow1 = sleepy ? "...GGMMMMMMMR..." : "...GMWEMMMWEM..."
        let eyeRow2 = "..GGMEEMMMMEEM.."
        let leg1 = (excited && step) ? ".DM..........MD." : ".DMM........MMD."
        let leg2 = (excited && step) ? "DD............DD" : ".DD..........DD."

        return [
            "................",
            "......YYRR......",
            ".....YYRRRR.....",
            "....GYYRRRRR....",
            "....GGYMRRRR....",
            "...GGGMMMMMRR...",
            eyeRow1,
            eyeRow2,
            "..GMMMMMMMMMMM..",
            "..LMMMMCCMMMMM..",
            "..LMMM....MMMM..",
            "..LMM......MMM..",
            ".DMM........MMD.",
            leg1,
            leg2,
            "................"
        ]
    }

    // 4. Gemini: Starry blue-violet 4-point star
    private static func geminiGrid(sleepy: Bool, excited: Bool, step: Bool) -> [String] {
        let eyeRow1 = sleepy ? "LLMMMMMMMMMMMMLL" : "LLMMMEEMMMMEEMLL"
        let eyeRow2 = ".DMMMEEMMMMEEMD."
        let arms = excited && step ? "..L.DMMMMMMD.L.." : "....DMMMMMMD...."
        let feet1 = step ? "...DD......DD..." : "....DD....DD...."
        let feet2 = step ? "...OO......OO..." : "....OO....OO...."

        return [
            ".......LL.......",
            ".......LM.......",
            "......LMM.......",
            "......LMMM......",
            ".....LLMMMD.....",
            "....LLMMMMMD....",
            "..LLLMMMMMMMD...",
            eyeRow1,
            eyeRow2,
            "..DDMMMMMMMMDD..",
            "...DDMMMMMMDD...",
            arms,
            "....DDMMMMDD....",
            "....DD....DD....",
            feet1,
            feet2
        ]
    }

    // 5. Muse: Vivid azure wavy "M"
    private static func museGrid(sleepy: Bool, excited: Bool, step: Bool) -> [String] {
        let eyeRow1 = sleepy ? ".DMMMMMMMMMMMMD." : ".DMMWEMMMMWEMMD."
        let eyeRow2 = ".DMMEEMMMMEEMMD."
        let tips1 = step ? "..DD...DD...DD.." : "..DDM..DD..MDD.."
        let tips2 = step ? ".OO....OO....OO." : "..OO...OO...OO.."
        let topWave = excited && step ? "..LL....LL......" : "...LL..........."

        return [
            "................",
            topWave,
            "..LLML...LL.....",
            ".LLMMML.LLML....",
            "LLMMMMMLLMMML.LL",
            "LMMMMMMMMMMMMMML",
            "DMMMMMMMMMMMMMMD",
            eyeRow1,
            eyeRow2,
            ".DMMCCMMMMCCMMD.",
            ".DMMMMMMMMMMMMD.",
            ".DDMMMDDDDMMMDD.",
            tips1,
            tips2,
            "................",
            "................"
        ]
    }

    // 6. Cursor: Sleek silver-white isometric 3D cube/prism cursor spirit
    private static func cursorGrid(sleepy: Bool, step: Bool) -> [String] {
        let eyeRow1 = sleepy ? ".DMMMMMMMMMMMMD." : ".DMMEEMMMMEEMMD."
        let eyeRow2 = sleepy ? ".DMMEEMMMMEEMMD." : ".DMMEEMMMMEEMMD."
        let feet1 = step ? "...DD......DD..." : "....DD....DD...."
        let feet2 = step ? "...OO......OO..." : "....OO....OO...."

        return [
            "................",
            "......LLLL......",
            "....LLLLLLLL....",
            "..LLLLLLLLLLLL..",
            ".LLLMMMMMMMMDDD.",
            ".LLMMMMMMMMMDDD.",
            ".LMMMMMMMMMMDDD.",
            eyeRow1,
            eyeRow2,
            ".DMMCCMMMMCCDDD.",
            "..DMMMMMMMMDDD..",
            "...DMMMMMMDDD...",
            "....DDMMMMDD....",
            ".....DDDDDD.....",
            feet1,
            feet2
        ]
    }

    // 7. Windsurf: Cyan ocean wave-crest spirit
    private static func windsurfGrid(sleepy: Bool, step: Bool) -> [String] {
        let eyeRow1 = sleepy ? ".DMMMMMMMMMMMMD." : ".DMMWEMMMMWEMMD."
        let eyeRow2 = ".DMMEEMMMMEEMMD."
        let feet1 = step ? "..DD...DD...DD.." : "...DD..DD..DD..."
        let feet2 = step ? "..OO...OO...OO.." : "...OO..OO..OO..."

        return [
            "................",
            ".....LLLLLL.....",
            "...LLLLMMMML....",
            "..LLLMMMMMMML...",
            ".LLMMMMMMMMMMM..",
            ".LMMMMMMMMMMMMD.",
            "DLMMMMMMMMMMMMD.",
            eyeRow1,
            eyeRow2,
            ".DMMCCMMMMCCMMD.",
            "..DMMMMMMMMMMD..",
            "..DDMMMMMMMMDD..",
            "...DDMMMMMMDD...",
            feet1,
            feet2,
            "................"
        ]
    }

    // 8. OpenCode: Indigo pixel terminal bracket block spirit
    private static func opencodeGrid(sleepy: Bool, step: Bool) -> [String] {
        let eyeRow1 = sleepy ? ".DMMMMMMMMMMMMD." : ".DMMWEMMMMWEMMD."
        let eyeRow2 = ".DMMEEMMMMEEMMD."
        let feet1 = step ? "...DD......DD..." : "....DD....DD...."
        let feet2 = step ? "...OO......OO..." : "....OO....OO...."

        return [
            "................",
            "..LLLLLLLLLLLL..",
            ".LMMMMMMMMMMMML.",
            ".LMMDDDDDDDDMML.",
            ".LMDMMMMMMMMDML.",
            ".LMDMMMMMMMMDML.",
            ".DMMMMMMMMMMMMD.",
            eyeRow1,
            eyeRow2,
            ".DMMCCMMMMCCMMD.",
            ".DMDMMMMMMMMDMD.",
            ".DMMDDDDDDDDMMD.",
            "..DDMMMMMMMMDD..",
            "....DD....DD....",
            feet1,
            feet2
        ]
    }

    // 9. Aider: Fresh emerald pair-coding spark spirit
    private static func aiderGrid(sleepy: Bool, step: Bool) -> [String] {
        let eyeRow1 = sleepy ? ".DMMMMMMMMMMMMD." : ".DMMWEMMMMWEMMD."
        let eyeRow2 = ".DMMEEMMMMEEMMD."
        let feet1 = step ? "...DD......DD..." : "....DD....DD...."
        let feet2 = step ? "...OO......OO..." : "....OO....OO...."

        return [
            "................",
            ".....LL..LL.....",
            "....LMMLLMM.....",
            "...LLMMMMMML....",
            "..LLMMMMMMMMML..",
            ".LLMMMMMMMMMMML.",
            ".DMMMMMMMMMMMMD.",
            eyeRow1,
            eyeRow2,
            ".DMMCCMMMMCCMMD.",
            "..DMMMMMMMMMMD..",
            "...DMMMMMMMMD...",
            "....DDMMMMDD....",
            "....DD....DD....",
            feet1,
            feet2
        ]
    }

    // Floating 8-bit status badges rendered above the sprite
    static func statusIcon(for state: AgentWorkState, frame: Int) -> ([String], [Character: Color])? {
        switch state {
        case .working:
            let k = (frame % 2 == 0) ? "L" : "G"
            let grid = [
                "..G....L..",
                ".GGGGGGGG.",
                "GWWWWWWWWG",
                "GW\(k)W\(k)W\(k)W\(k)G",
                "GWWWWWWWWG",
                ".GGGGGGGG."
            ]
            return (grid, [
                "G": Color(hex: "#22C55E"),
                "L": Color(hex: "#86EFAC"),
                "W": Color(hex: "#14532D")
            ])

        case .thinking:
            let d1: Character = (frame % 3 == 0) ? "A" : "D"
            let d2: Character = (frame % 3 == 1) ? "A" : "D"
            let d3: Character = (frame % 3 == 2) ? "A" : "D"
            let grid = [
                ".WWWWWWWW.",
                "WWWWWWWWWW",
                "W\(d1)WW\(d2)WW\(d3)WW",
                "WWWWWWWWWW",
                ".WWWWWWWW.",
                "..WW......",
                ".W........"
            ]
            return (grid, [
                "W": Color(hex: "#F8FAFC"),
                "D": Color(hex: "#64748B"),
                "A": Color(hex: "#2563EB")
            ])

        case .approval:
            let bg = (frame % 2 == 0) ? Color(hex: "#FF3B5C") : Color(hex: "#FF6B81")
            let grid = [
                ".RRRRRR.",
                "RRRWWRRR",
                "RRRWWRRR",
                "RRRWWRRR",
                "RRRRRRRR",
                "RRRWWRRR",
                ".RRRRRR.",
                "..RR...."
            ]
            return (grid, [
                "R": bg,
                "W": Color(hex: "#FFFFFF")
            ])

        case .stuck:
            let grid = [
                "...BB...",
                "..BLBB..",
                "..BLBB..",
                ".BLLBBB.",
                ".BBBBBB.",
                ".BBBBBB.",
                "..BBBB.."
            ]
            return (grid, [
                "B": Color(hex: "#38BDF8"),
                "L": Color(hex: "#E0F2FE")
            ])

        case .waitingReply:
            let bg = (frame % 2 == 0) ? Color(hex: "#06B6D4") : Color(hex: "#22D3EE")
            let grid = [
                ".CCCCCCCC.",
                "CCWWWWWWCC",
                "CCWCCCCWCC",
                "CCCCCWWCCC",
                "CCCCWCCCCC",
                "CCCCCCCCCC",
                "CCCCWCCCCC",
                ".CCCCCCCC.",
                "..CC......"
            ]
            return (grid, [
                "C": bg,
                "W": Color(hex: "#FFFFFF")
            ])

        case .idle:
            let grid = (frame % 4 < 2) ? [
                "....ZZZZ",
                "......Z.",
                ".....Z..",
                "....ZZZZ",
                "zzz.....",
                "..z.....",
                ".z......",
                "zzz....."
            ] : [
                "...ZZZZ.",
                ".....Z..",
                "....Z...",
                "...ZZZZ.",
                ".zzz....",
                "...z....",
                "..z.....",
                ".zzz...."
            ]
            return (grid, [
                "Z": Color(hex: "#CBD5E1"),
                "z": Color(hex: "#94A3B8")
            ])

        case .offline:
            return nil
        }
    }
}
