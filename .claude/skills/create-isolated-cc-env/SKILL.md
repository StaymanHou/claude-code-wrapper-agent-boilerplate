---
name: create-isolated-cc-env
description: >-
  Create a new isolated Claude Code environment on macOS — a separate profile
  with its own CLAUDE.md, skills, subagents, MCP servers, memory, projects,
  history, and state, invoked via a `claude-<name>` shell wrapper. Use when the
  user asks to "create an isolated claude environment", "make a separate claude
  config/profile", "wrap claude with its own config", or similar. macOS only.
---

# Create an isolated Claude Code environment (macOS)

This skill creates a fully isolated Claude Code profile using `CLAUDE_CONFIG_DIR`.
The mechanics live in `scripts/create-env.sh` (deterministic, idempotent) — your
job is to gather the profile name, invoke the script, and relay its report plus
two caveats honestly. **Do not reimplement the mechanics inline** — the script
encodes lessons that are easy to get wrong (see below).

## The verified mechanism — and why (read before changing anything)

The correct isolation mechanism on macOS is **`CLAUDE_CONFIG_DIR`**, not a `HOME`
override. This was learned the hard way. Do not regress to a `HOME` override, and
do not "fix" auth by moving `$HOME`.

1. **`CLAUDE_CONFIG_DIR` is the right tool.** It cleanly isolates config, MCP
   servers, skills, subagents, memory, `projects/` state, `history.jsonl`, and
   `settings.json`, with **zero** collateral damage to keychain, git, or ssh.
2. **A `HOME` override is a trap on macOS.** On macOS the auth token lives in the
   **login Keychain**, located via `$HOME/Library/Keychains`. Override `$HOME`
   and macOS finds no keychain there: login *succeeds* (OAuth token obtained) but
   the token **can't persist** → the next render shows "Not logged in". It also
   breaks Claude's binary discovery (`$HOME/.local/bin/claude`), producing
   "claude command missing or broken" warnings.
3. **This is CONFIG isolation, NOT a filesystem sandbox.** The process runs as the
   user with full filesystem access, and the auth *token* still lives in the
   shared login keychain — the two profiles are not cryptographically separated
   at the auth layer. Surface this to the user; never claim it's a sandbox.
4. **Never bake a `cd` into the wrapper by default.** An earlier version force-`cd`'d
   into a fixed project dir; a later session then believed Claude was "broken"
   ("always loads the wrong directory") and burned time chasing a non-bug. The
   default wrapper launches in the **current** directory, exactly like plain
   `claude`. (Pinned-dir is available as a documented opt-in — see below.)
5. **The isolated env gets a guard `CLAUDE.md`** telling agents/subagents never to
   touch `~/.claude` and to check `$CLAUDE_CONFIG_DIR` before editing any config.
   This exists because a `statusline-setup` subagent once edited
   `~/.claude/settings.json` while a session ran under an isolated config dir —
   silently no-op'ing and clobbering an unrelated global setting.
6. **Verify claims before acting; retract speculation.** The original request came
   from a web guide that led with the wrong mechanism. Verify against reality
   (this skill, the `claude-code-guide` agent, local inspection) and never make a
   confident recommendation you can't confirm.

## Procedure

### 1. Gather the profile name
Ask the user for a short profile name if not given (lowercase letters, digits,
hyphens — e.g. `presentation`, `research`, `client-x`). Derives:
- config dir: `~/.config/claude-<name>`
- wrapper function: `claude-<name>`

### 2. Run the create script
```
bash .claude/skills/create-isolated-cc-env/scripts/create-env.sh <name>
```
The script runs pre-flight checks (macOS, `claude` on PATH, rc file exists, name
free), creates the config dir, seeds a guard `CLAUDE.md` + minimal `settings.json`,
appends a block-delimited `claude-<name>()` wrapper to `~/.zshrc` (idempotent —
won't duplicate), then verifies end-to-end and prints a report.

- It **refuses to clobber** an existing config dir unless you pass `--force`.
- To target a non-default rc file: `--rc <path>`.
- If pre-flight fails (e.g. not macOS, no `claude`), it exits loud — relay the
  error; do not work around it.

### 3. Relay the report + the two caveats
Report what was created and the activation steps (`source ~/.zshrc; claude-<name>`).
Always surface, in your own words:
- **First-run auth:** the first launch prompts for authentication once — that's
  expected and confirms isolation is working.
- **Config isolation ≠ sandbox:** it isolates config/MCP/skills/memory/etc., but
  the process still has full filesystem access and shares the login keychain.

## Pinned working directory (opt-in only — has a footgun history)

By default the wrapper launches in the current directory. If — and only if — the
user explicitly wants the profile pinned to one fixed folder, they can edit the
wrapper block in `~/.zshrc` to:
```zsh
claude-<name>() {
    ( cd "$HOME/some/fixed/dir" && CLAUDE_CONFIG_DIR="$HOME/.config/claude-<name>" claude "$@" )
}
```
**Warn them first:** this exact pattern previously made a later session think
Claude was broken ("always loads the wrong directory"), because the wrapper
ignores the directory you launch from. Only add it on explicit request.

## Teardown

To cleanly remove a profile (rc block + config dir; never touches `~/.claude`,
`~/.gitconfig`, or the keychain):
```
bash .claude/skills/create-isolated-cc-env/scripts/remove-env.sh <name>
```
Add `--yes` to skip the confirmation prompt (e.g. in tests). `--rc <path>` targets
a non-default rc file.
