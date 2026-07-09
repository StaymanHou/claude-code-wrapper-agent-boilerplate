#!/usr/bin/env bash
#
# create-env.sh — create an isolated Claude Code environment on macOS.
#
# Isolates config / MCP servers / skills / subagents / memory / projects /
# history / state to a dedicated CLAUDE_CONFIG_DIR, while sharing the real
# $HOME so auth (login keychain), git, and ssh keep working unchanged.
#
# This is the mechanism verified to work on macOS. Read WHY in the skill's
# SKILL.md before you consider changing it. In short:
#   - CLAUDE_CONFIG_DIR is the correct isolation mechanism.
#   - A HOME override is NOT — on macOS it breaks Keychain auth (login
#     succeeds but the token can't persist -> "Not logged in") and Claude's
#     binary discovery. Do not "fix" this script by overriding HOME.
#   - This is CONFIG isolation, NOT a filesystem sandbox. The process still
#     runs as you with full filesystem access, and the auth token still
#     lives in your shared login keychain.
#
# Usage:
#   create-env.sh <profile-name> [--force] [--rc <path>]
#
#   <profile-name>   lowercase letters, digits, hyphens (e.g. "presentation")
#   --force          re-seed even if the config dir already exists
#   --rc <path>      shell rc file to append the wrapper to (default: ~/.zshrc)
#
set -euo pipefail

# ---------------------------------------------------------------------------
# Args
# ---------------------------------------------------------------------------
NAME=""
FORCE=0
RC_FILE="$HOME/.zshrc"

while [ $# -gt 0 ]; do
  case "$1" in
    --force) FORCE=1; shift ;;
    --rc)    RC_FILE="${2:?--rc needs a path}"; shift 2 ;;
    -*)      echo "error: unknown flag: $1" >&2; exit 2 ;;
    *)
      if [ -n "$NAME" ]; then echo "error: unexpected extra argument: $1" >&2; exit 2; fi
      NAME="$1"; shift ;;
  esac
done

# ---------------------------------------------------------------------------
# Validate profile name
# ---------------------------------------------------------------------------
if [ -z "$NAME" ]; then
  echo "usage: create-env.sh <profile-name> [--force] [--rc <path>]" >&2
  exit 2
fi
if ! printf '%s' "$NAME" | grep -Eq '^[a-z0-9][a-z0-9-]*$'; then
  echo "error: profile name must match ^[a-z0-9][a-z0-9-]*$ (lowercase, digits, hyphens); got: '$NAME'" >&2
  exit 2
fi

FUNC="claude-$NAME"
CONFIG_DIR="$HOME/.config/claude-$NAME"

# ---------------------------------------------------------------------------
# Pre-flight checks (fail loud, no speculation)
# ---------------------------------------------------------------------------
echo "==> Pre-flight checks"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "error: this script is macOS-only (uname -s = '$(uname -s)'). The verified" >&2
  echo "       CLAUDE_CONFIG_DIR isolation and its caveats were validated on macOS." >&2
  exit 1
fi
echo "  ok: macOS (Darwin)"

if ! command -v claude >/dev/null 2>&1; then
  echo "error: 'claude' not found on PATH. Install Claude Code first." >&2
  exit 1
fi
echo "  ok: claude on PATH ($(command -v claude))"

if [ ! -f "$RC_FILE" ]; then
  echo "error: shell rc file not found: $RC_FILE" >&2
  echo "       Create it first, or pass --rc <path> to target a different file." >&2
  exit 1
fi
echo "  ok: rc file exists ($RC_FILE)"

# Refuse to clobber an existing env unless --force.
if [ -e "$CONFIG_DIR" ] && [ "$FORCE" -ne 1 ]; then
  echo "error: config dir already exists: $CONFIG_DIR" >&2
  echo "       Re-run with --force to re-seed it, or pick a different name." >&2
  exit 1
fi

# Detect whether the wrapper function is already present (idempotency).
FUNC_PRESENT=0
if grep -Eq "^${FUNC}\(\)" "$RC_FILE" 2>/dev/null; then
  FUNC_PRESENT=1
  echo "  note: wrapper '${FUNC}()' already present in $RC_FILE — will not duplicate"
fi

# ---------------------------------------------------------------------------
# Create the isolated config dir + seed files
# ---------------------------------------------------------------------------
echo "==> Creating isolated config dir"
mkdir -p "$CONFIG_DIR"
echo "  created: $CONFIG_DIR"

# Guard CLAUDE.md — seeded once; never overwritten unless --force.
CLAUDE_MD="$CONFIG_DIR/CLAUDE.md"
if [ ! -f "$CLAUDE_MD" ] || [ "$FORCE" -eq 1 ]; then
  cat > "$CLAUDE_MD" <<EOF
# Global instructions — claude-$NAME config

This Claude Code config directory (\`CLAUDE_CONFIG_DIR=$CONFIG_DIR\`) is a
**separate, non-default config root** from \`~/.claude/\`. Any session running
under this config dir is isolated from the default one on purpose.

## Never touch \`~/.claude/\`

**Never read or write anything under \`~/.claude/\` (the default Claude Code
config dir) from a session running here.** All settings, skills, permissions,
and other config for sessions under this config dir live under
\`$CONFIG_DIR/\` instead — e.g. \`settings.json\` is at
\`$CONFIG_DIR/settings.json\`, not \`~/.claude/settings.json\`.

This applies to every kind of config change: \`statusLine\`, \`permissions\`,
hooks, skills, etc. Before editing any Claude Code config file, confirm which
config dir is actually active (check \`\$CLAUDE_CONFIG_DIR\`) rather than
assuming \`~/.claude\`. If delegating a config change to a subagent (e.g.
\`statusline-setup\`), tell it explicitly which config dir to target.

**Why this matters:** a \`statusline-setup\` subagent once edited
\`~/.claude/settings.json\` believing it was the active config, when the session
was actually running out of an isolated \`CLAUDE_CONFIG_DIR\`. The edit silently
had no effect on the running session and clobbered an unrelated global setting
until caught and reverted.
EOF
  echo "  seeded: $CLAUDE_MD"
else
  echo "  kept:   $CLAUDE_MD (already exists; use --force to overwrite)"
fi

# Minimal settings.json — seeded once; never overwritten unless --force.
SETTINGS="$CONFIG_DIR/settings.json"
if [ ! -f "$SETTINGS" ] || [ "$FORCE" -eq 1 ]; then
  cat > "$SETTINGS" <<'EOF'
{
  "theme": "dark",
  "tui": "fullscreen",
  "cleanupPeriodDays": 99999
}
EOF
  echo "  seeded: $SETTINGS"
else
  echo "  kept:   $SETTINGS (already exists; use --force to overwrite)"
fi

# ---------------------------------------------------------------------------
# Append the wrapper function to the rc file (idempotent, block-delimited)
# ---------------------------------------------------------------------------
echo "==> Wiring the shell wrapper"
if [ "$FUNC_PRESENT" -eq 0 ]; then
  # Block markers let remove-env.sh excise exactly this block later.
  cat >> "$RC_FILE" <<EOF

# >>> claude-$NAME (isolated Claude Code profile) >>>
# CLAUDE_CONFIG_DIR isolates config, MCP servers, skills, subagents, memory,
# projects, history, and state to $CONFIG_DIR — separate from your
# default ~/.claude. Real HOME is preserved, so Keychain/git/ssh work normally.
# Behaves exactly like plain \`claude\` otherwise, including launching in the
# CURRENT directory (no forced cd).
# NOTE: this isolates CONFIG, not the filesystem; on macOS the auth token
# still lives in your shared login keychain.
$FUNC() {
    CLAUDE_CONFIG_DIR="$CONFIG_DIR" claude "\$@"
}
# <<< claude-$NAME (isolated Claude Code profile) <<<
EOF
  echo "  appended '${FUNC}()' to $RC_FILE"
else
  echo "  skipped append (already present)"
fi

# ---------------------------------------------------------------------------
# Verify end-to-end (honest — report what actually holds)
# ---------------------------------------------------------------------------
echo "==> Verifying"
FAIL=0

[ -d "$CONFIG_DIR" ] && echo "  ok: config dir exists" || { echo "  FAIL: config dir missing"; FAIL=1; }
[ -f "$CLAUDE_MD" ]  && echo "  ok: guard CLAUDE.md seeded" || { echo "  FAIL: CLAUDE.md missing"; FAIL=1; }
[ -f "$SETTINGS" ]   && echo "  ok: settings.json seeded" || { echo "  FAIL: settings.json missing"; FAIL=1; }

if grep -Eq "^${FUNC}\(\)" "$RC_FILE"; then
  echo "  ok: wrapper present in $RC_FILE"
else
  echo "  FAIL: wrapper not found in $RC_FILE"; FAIL=1
fi

# Confirm the function resolves and points at the right config dir in a fresh
# interactive shell (this is what the user will actually get).
if command -v zsh >/dev/null 2>&1; then
  RESOLVED="$(zsh -ic "type $FUNC 2>/dev/null; functions $FUNC 2>/dev/null" 2>/dev/null || true)"
  if printf '%s' "$RESOLVED" | grep -q "$CONFIG_DIR"; then
    echo "  ok: '${FUNC}' resolves in a fresh zsh and references $CONFIG_DIR"
  else
    echo "  WARN: could not confirm '${FUNC}' in a fresh zsh (may need a new shell / source $RC_FILE)"
  fi
fi

if [ "$FAIL" -ne 0 ]; then
  echo "==> FAILED — see errors above" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------
cat <<EOF

==> Done. Isolated Claude Code profile 'claude-$NAME' is ready.

  Config dir : $CONFIG_DIR
  Wrapper    : $FUNC   (in $RC_FILE)
  Seeded     : CLAUDE.md (guard), settings.json

To activate:
  source $RC_FILE
  $FUNC

Notes:
  - First run prompts for authentication once — that confirms isolation is
    working. Anything you install under this profile (MCP servers, skills,
    subagents, memory) stays in $CONFIG_DIR, leaving ~/.claude untouched.
  - This is CONFIG isolation, NOT a filesystem sandbox: the process runs as
    you with full filesystem access, and on macOS the auth token still lives
    in your shared login keychain. The two profiles are not cryptographically
    separated at the auth layer.
EOF
