# Changes made on Windows that the macOS app should take over

Hand this list to the macOS maintainer at the end of a working day.

## 2026-12-17
1. **16 interface languages** (mac has zh and en). Tables: `windows/lang/*.json`, ids in `en.json`;
   `rep_*` ids translate the reporter's sentences (`windows/i18n.py` `from_english`). Language menu with "System default".
2. **Make usage bars discoverable** (still OFF by default, still explained before enabling):
   - detail card shows a "Turn on usage bars" button when that provider is installed but off; it opens Setup
   - menu shows the same entry while no provider is enabled
   - Setup shows the usage checkboxes directly, not folded under "I'll set it up myself"
   - hover text says to click the pet
3. Worth checking on mac (seen on Windows): Antigravity treated a `PreToolUse` hook answering `{}` as a denial.
4. **Setup window for people who do not know what a command line is** (replaces item 2's last-but-one point;
   see `windows/dialogs.py` `Onboarding`):
   - three numbered steps: choose pets, usage (optional), done
   - one card per source with exactly one button; never a greyed-out control
   - on: "✓ On" plus the numbers just read; off: big "Turn on" plus one plain sentence
   - tool missing: "One small tool is missing" plus "Let my AI help me install it" (copies a prompt that requires consent)
   - commands only behind "Details"; the window re-checks every 2 s, so a fresh install appears without restarting
     (Windows re-reads PATH from the registry; mac should re-check its CLI paths)
   - detail card shows "How do I turn this on?" when the tool is missing
5. **One AI help per purpose**: the big "Copy for my AI" block at the bottom is gone; a small link at the top offers
   help with the whole page. The per-tool button reads "Copy a request for help" with a one-line note. After copying,
   say where to paste it. The two prompts start differently (set up AgentPets / install this tool).
