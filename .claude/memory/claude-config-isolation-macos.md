---
name: claude-config-isolation-macos
description: "On macOS, isolate a Claude Code profile with CLAUDE_CONFIG_DIR, never a HOME override (HOME override breaks keychain auth)."
metadata: 
  node_type: memory
  type: reference
  originSessionId: 2fc23442-04a7-4ca0-96f0-0624b2c3b297
---

To run an isolated Claude Code profile on macOS (separate CLAUDE.md, skills, subagents, MCP servers, memory, projects, history, state), use `CLAUDE_CONFIG_DIR` — NOT a `HOME` override.

- **Why HOME override fails on macOS:** the login keychain is located via `$HOME/Library/Keychains`. Override `$HOME` and macOS finds no keychain there — OAuth login *succeeds* but the token can't persist, so the next render shows "Not logged in". It also breaks Claude's binary discovery (`$HOME/.local/bin/claude` → "claude command missing/broken" warnings).
- **CLAUDE_CONFIG_DIR is the clean mechanism:** isolates all config with zero collateral to keychain/git/ssh (real `$HOME` preserved).
- **It is CONFIG isolation, NOT a filesystem sandbox:** the process still runs as the user with full FS access, and the auth token still lives in the shared login keychain — profiles are not cryptographically separated at the auth layer.
- **Wrapper gotcha:** don't bake a `cd` into the `claude-<name>()` shell wrapper by default — it makes later sessions think Claude "loads the wrong directory". Default to launching in the current dir.
- **Reusable tooling for this exists:** the `create-isolated-cc-env` skill in the claude-code-wrapper-agent-boilerplate repo (scripts/create-env.sh, remove-env.sh) automates all of the above.
