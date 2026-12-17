# Contributing to AgentPets

We welcome contributions — especially new AI agent definitions, crisp 16×16 logo pixel sprites, new pixel accessories, and hook/quota integrations!

> **Using an AI coding agent to contribute or customize your fork?** Read [AGENTS.md](AGENTS.md) first — it has the full architecture map, JSON schemas, pixel palette legend, and step-by-step modification recipes.

## Adding a New Agent

1. **`Sources/Models.swift`**: Add a new case to `AgentID` with `shortLabel`, `displayName`, `isCLI`, `primaryHex`, and `accentHex`.
2. **`Sources/PixelArt.swift`**: Add a 16×16 ASCII pixel grid (`16` rows × `16` chars) and base color palette in `SpriteLibrary`.
3. **`Sources/ProcessMonitor.swift`**: Add installation detection in `detectInstalledAgents()` and process matching in `sample()`.
4. **`Sources/StatusEngine.swift`**: Add default launch/activate app candidates in `defaultApps(for:)` and `jumpToAgent(_:)`.

## Adding a New Pixel Accessory

1. Add a new case to `PetAccessory` in `Sources/Models.swift`.
2. Add its pixel overlay in `SpriteLibrary.applyAccessory(_:to:sleepy:)` in `Sources/PixelArt.swift`.

## Local Build & Test

```bash
./build.sh
./install.sh
```

Then open the menu bar `✦` → **Demo** (演示模式) or **Customize…** (装扮…) to preview your changes live!
