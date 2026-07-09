#!/usr/bin/env bash
#
# remove-env.sh — cleanly remove an isolated Claude Code environment created
# by create-env.sh.
#
# Removes ONLY:
#   - the block-delimited wrapper function from the rc file, and
#   - the isolated config dir ~/.config/claude-<name>
#
# It NEVER touches ~/.claude (the default config), your real ~/.gitconfig, or
# your login keychain. If something outside this env is symlinked in (it never
# is, by create-env.sh's design), only the link is removed, never the target.
#
# Usage:
#   remove-env.sh <profile-name> [--yes] [--rc <path>]
#
#   <profile-name>   the same name passed to create-env.sh
#   --yes            skip the confirmation prompt (non-interactive)
#   --rc <path>      shell rc file to edit (default: ~/.zshrc)
#
set -euo pipefail

NAME=""
ASSUME_YES=0
RC_FILE="$HOME/.zshrc"

while [ $# -gt 0 ]; do
  case "$1" in
    --yes|-y) ASSUME_YES=1; shift ;;
    --rc)     RC_FILE="${2:?--rc needs a path}"; shift 2 ;;
    -*)       echo "error: unknown flag: $1" >&2; exit 2 ;;
    *)
      if [ -n "$NAME" ]; then echo "error: unexpected extra argument: $1" >&2; exit 2; fi
      NAME="$1"; shift ;;
  esac
done

if [ -z "$NAME" ]; then
  echo "usage: remove-env.sh <profile-name> [--yes] [--rc <path>]" >&2
  exit 2
fi
if ! printf '%s' "$NAME" | grep -Eq '^[a-z0-9][a-z0-9-]*$'; then
  echo "error: profile name must match ^[a-z0-9][a-z0-9-]*$; got: '$NAME'" >&2
  exit 2
fi

FUNC="claude-$NAME"
CONFIG_DIR="$HOME/.config/claude-$NAME"
START_MARK="# >>> claude-$NAME (isolated Claude Code profile) >>>"
END_MARK="# <<< claude-$NAME (isolated Claude Code profile) <<<"

# Hard safety guard: never operate on the default config dir path.
case "$CONFIG_DIR" in
  "$HOME/.claude"|"$HOME/.claude/"*)
    echo "error: refusing to operate on the default config dir." >&2; exit 1 ;;
esac

echo "About to remove isolated profile 'claude-$NAME':"
[ -e "$CONFIG_DIR" ] && echo "  - config dir : $CONFIG_DIR" || echo "  - config dir : (not present)"
if grep -qF "$START_MARK" "$RC_FILE" 2>/dev/null; then
  echo "  - wrapper    : block in $RC_FILE"
else
  echo "  - wrapper    : (block not found in $RC_FILE)"
fi

if [ "$ASSUME_YES" -ne 1 ]; then
  printf "Proceed? [y/N] "
  read -r ans
  case "$ans" in
    y|Y|yes|YES) ;;
    *) echo "aborted."; exit 0 ;;
  esac
fi

# ---------------------------------------------------------------------------
# Remove the wrapper block from the rc file (only between the markers)
# ---------------------------------------------------------------------------
if grep -qF "$START_MARK" "$RC_FILE" 2>/dev/null; then
  TMP="$(mktemp)"
  # Delete everything from the start marker through the end marker, inclusive.
  awk -v s="$START_MARK" -v e="$END_MARK" '
    $0 == s {skip=1}
    skip==0 {print}
    $0 == e {skip=0}
  ' "$RC_FILE" > "$TMP"
  # Collapse a leading blank line left by the removed block, keep file tidy.
  cp "$TMP" "$RC_FILE"
  rm -f "$TMP"
  echo "==> removed wrapper block from $RC_FILE"
else
  echo "==> no wrapper block to remove in $RC_FILE"
fi

# ---------------------------------------------------------------------------
# Remove the isolated config dir
# ---------------------------------------------------------------------------
if [ -e "$CONFIG_DIR" ]; then
  rm -rf "$CONFIG_DIR"
  echo "==> removed config dir $CONFIG_DIR"
else
  echo "==> config dir already gone: $CONFIG_DIR"
fi

echo "==> Done. Removed isolated profile 'claude-$NAME'."
echo "    (~/.claude, ~/.gitconfig, and your keychain were not touched.)"
echo "    Open a new shell or 'source $RC_FILE' so the removed function clears."
