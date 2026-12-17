# AgentPets for Windows

Requires Windows 10/11 and Python 3.9+ (with tkinter, included in the python.org installer). No other packages.

```powershell
python windows\install.py                       # install, add agent hooks, start with Windows
python windows\install.py --no-hooks            # install without touching agent configs
python windows\install.py --with-claude-quota   # also sync usage through Claude Code's statusLine
python windows\install.py --remove              # uninstall
```

Try it without installing: `pythonw windows\agent_pets.pyw --demo`. Tests: `python windows\test_windows.py`.

This is a port of the macOS app with the same features, plus 16 interface languages (`lang/*.json`; translations have
not been reviewed by native speakers, corrections are welcome).

## Differences from macOS
| macOS | Windows |
|---|---|
| Menu bar item | Tray icon; the same menu also opens by right-clicking a pet |
| Antigravity `PreToolUse` hook | Not installed: it denied every tool when the hook answered `{}`. Running tools and pending approvals are read from the local transcript |
| Frosted background | Translucent plate with system blur |
| Soft glow behind pets | Halo of pixels |
| "On top" off: desktop level | Behind other windows |
| LaunchAgent | `Run` registry key, switchable in the menu |

`sprites.py` is generated from `Sources/PixelArt.swift` by `gen_sprites.py`.
