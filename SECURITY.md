# Security & Privacy Policy

AgentPets is designed from the ground up to be safe for developer workstations:

- **Zero Network Access**: AgentPets makes no outbound or inbound network connections.
- **Local-Only State**: Status JSON files are written strictly to `~/.local/share/agent-pets/status/` with atomic file replacement.
- **No Credential Access**: AgentPets never reads `~/.ssh`, `.env` files, API keys, OAuth tokens, or chat transcripts.
- **Safe Hook Installation**: `scripts/install-hooks.py` always creates a `.bak.agent-pets` backup before appending hooks to existing configurations, and `uninstall.sh` removes only AgentPets-owned hook entries.
