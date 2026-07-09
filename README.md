# claude-code-wrapper-agent-boilerplate

Reusable boilerplate for creating **isolated Claude Code environments** on macOS —
separate profiles, each with its own `CLAUDE.md`, skills, subagents, MCP servers,
memory, projects, history, and state, invoked through a dedicated `claude-<name>`
shell wrapper. Everything else (auth, git, ssh, the current working directory)
behaves exactly like plain `claude`.

## Quickstart

```bash
# Create a profile named "research"
bash .claude/skills/create-isolated-cc-env/scripts/create-env.sh research

# Activate and use it
source ~/.zshrc
claude-research      # launches in the current dir, isolated config under ~/.config/claude-research

# Remove it cleanly when done
bash .claude/skills/create-isolated-cc-env/scripts/remove-env.sh research
```

Or, from inside Claude Code, just ask: *"create an isolated claude environment
called research"* — the `create-isolated-cc-env` skill drives the same scripts.

## What you get per profile

| Path | Purpose |
|------|---------|
| `~/.config/claude-<name>/` | The isolated config root (`CLAUDE_CONFIG_DIR`) |
| `~/.config/claude-<name>/CLAUDE.md` | Seeded guard: never touch `~/.claude`; check `$CLAUDE_CONFIG_DIR` before editing config |
| `~/.config/claude-<name>/settings.json` | Minimal defaults (theme, tui, `cleanupPeriodDays: 99999` so session logs are effectively never auto-pruned) — customize freely |
| `claude-<name>()` in `~/.zshrc` | Block-delimited wrapper that sets `CLAUDE_CONFIG_DIR` and runs `claude` |

## Why this exists — the mistakes it encodes

This boilerplate is the distilled result of setting up one such profile the hard
way. The mistakes it prevents:

1. **Wrong mechanism.** A web guide led with a **`HOME` override**. On macOS that
   breaks the login Keychain — auth *succeeds* but can't persist ("Not logged
   in") — and breaks binary discovery. The correct mechanism is
   **`CLAUDE_CONFIG_DIR`**, which isolates config with zero collateral damage.
2. **Speculative fixes.** An unverified "force token-file auth" env var was
   suggested, then retracted. Verify before recommending.
3. **A baked-in `cd`.** An early wrapper force-`cd`'d into a fixed folder, so a
   later session thought Claude was "broken" (always loaded the wrong directory).
   The default wrapper launches in the current directory; pinning is opt-in only.
4. **Subagent config confusion.** A `statusline-setup` subagent edited
   `~/.claude/settings.json` while the session ran under an isolated config dir —
   silently no-op'ing and clobbering an unrelated global setting. Every profile is
   seeded with a `CLAUDE.md` guard against exactly this.

## Important: config isolation ≠ sandbox

This isolates **config** (settings, MCP, skills, subagents, memory, projects,
history, state). It is **not** a filesystem sandbox — the process runs as your
user with full filesystem access, and on macOS the auth token still lives in your
shared login keychain, so profiles are not cryptographically separated at the auth
layer. For true filesystem confinement, use a real sandbox/container.

## Scope

macOS only. The scripts assert `Darwin` and exit otherwise — the mechanism and its
caveats were verified on macOS, and the keychain behavior that drives the design is
macOS-specific.

## Layout

```
.claude/skills/create-isolated-cc-env/
  SKILL.md               # procedure + the verified rationale (read before changing)
  scripts/create-env.sh  # parameterized, idempotent creator with pre-flight + verify
  scripts/remove-env.sh  # clean teardown (never touches ~/.claude / gitconfig / keychain)
README.md
```
