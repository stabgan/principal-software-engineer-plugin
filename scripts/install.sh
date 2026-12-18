#!/usr/bin/env bash
# Install the principal-software-engineer skills into a coding harness's skills folder.
#
# Usage:
#   scripts/install.sh [--global] [--list] <target> [<target> ...]
#
# Targets (project scope unless --global):
#   claude      .claude/skills/          (Claude Code; global: ~/.claude/skills/)
#   agents      .agents/skills/          (universal: Codex, Cursor, Gemini CLI, Copilot CLI, OpenCode, ...)
#   cursor      .cursor/skills/          (global: ~/.cursor/skills/)
#   codex       .agents/skills/          (global: ~/.agents/skills/)
#   gemini      .gemini/skills/          (global: ~/.gemini/skills/)
#   copilot     .github/skills/          (global: ~/.copilot/skills/)
#   windsurf    .windsurf/skills/        (global: ~/.codeium/windsurf/skills/)
#   devin       .devin/skills/           (global: ~/.config/devin/skills/)
#   cline       .cline/skills/           (global: ~/.cline/skills/)
#   continue    .continue/skills/        (global: ~/.continue/skills/)
#   opencode    .opencode/skills/        (global: ~/.config/opencode/skills/)
#   aider       no skills folder — prints the --read command for the conventions file
#
# Project scope writes into the current directory (run from your project root).
# Personal scope (--global) writes into your home directory, for every project.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/skills"
AIDER="$ROOT/harnesses/aider/CONVENTIONS.md"

usage() {
  sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

list_targets() {
  cat <<'EOF'
Target      Project path            Global path
----------  ----------------------  --------------------------------
claude      .claude/skills/         ~/.claude/skills/
agents      .agents/skills/         ~/.agents/skills/
cursor      .cursor/skills/         ~/.cursor/skills/
codex       .agents/skills/         ~/.agents/skills/
gemini      .gemini/skills/         ~/.gemini/skills/
copilot     .github/skills/         ~/.copilot/skills/
windsurf    .windsurf/skills/       ~/.codeium/windsurf/skills/
devin       .devin/skills/          ~/.config/devin/skills/
cline       .cline/skills/          ~/.cline/skills/
continue    .continue/skills/       ~/.continue/skills/
opencode    .opencode/skills/       ~/.config/opencode/skills/
aider       (--read CONVENTIONS.md)  (--read CONVENTIONS.md)
EOF
}

dest_for() {
  local target="$1" global="$2"
  case "$target" in
    claude)   if [ "$global" = 1 ]; then echo "$HOME/.claude/skills";   else echo "$PWD/.claude/skills"; fi ;;
    agents)   if [ "$global" = 1 ]; then echo "$HOME/.agents/skills";   else echo "$PWD/.agents/skills"; fi ;;
    cursor)   if [ "$global" = 1 ]; then echo "$HOME/.cursor/skills";   else echo "$PWD/.cursor/skills"; fi ;;
    codex)    if [ "$global" = 1 ]; then echo "$HOME/.agents/skills";   else echo "$PWD/.agents/skills"; fi ;;
    gemini)   if [ "$global" = 1 ]; then echo "$HOME/.gemini/skills";   else echo "$PWD/.gemini/skills"; fi ;;
    copilot)  if [ "$global" = 1 ]; then echo "$HOME/.copilot/skills";  else echo "$PWD/.github/skills"; fi ;;
    windsurf) if [ "$global" = 1 ]; then echo "$HOME/.codeium/windsurf/skills"; else echo "$PWD/.windsurf/skills"; fi ;;
    devin)    if [ "$global" = 1 ]; then echo "$HOME/.config/devin/skills"; else echo "$PWD/.devin/skills"; fi ;;
    cline)    if [ "$global" = 1 ]; then echo "$HOME/.cline/skills";    else echo "$PWD/.cline/skills"; fi ;;
    continue) if [ "$global" = 1 ]; then echo "$HOME/.continue/skills"; else echo "$PWD/.continue/skills"; fi ;;
    opencode) if [ "$global" = 1 ]; then echo "$HOME/.config/opencode/skills"; else echo "$PWD/.opencode/skills"; fi ;;
    *) return 1 ;;
  esac
}

global=0
targets=()
for arg in "$@"; do
  case "$arg" in
    --global|-g) global=1 ;;
    --list|-l) list_targets; exit 0 ;;
    --help|-h) usage; exit 0 ;;
    -*) echo "Unknown flag: $arg" >&2; usage >&2; exit 2 ;;
    *) targets+=("$arg") ;;
  esac
done

if [ "${#targets[@]}" -eq 0 ]; then
  usage
  exit 2
fi

for target in "${targets[@]}"; do
  if [ "$target" = "aider" ]; then
    echo "aider has no skills folder. Load the conventions file instead:"
    echo "  aider --read \"$AIDER\""
    echo "  # or inside a session:  /read \"$AIDER\""
    continue
  fi
  if ! dest="$(dest_for "$target" "$global")"; then
    echo "Unknown target: $target" >&2
    list_targets >&2
    exit 2
  fi
  mkdir -p "$dest"
  cp -R "$SRC/." "$dest/"
  echo "Installed $(ls -1 "$SRC" | wc -l | tr -d ' ') skills into $dest ($target)"
done

echo
echo "Reload the harness or start a new session, then check its skill list for:"
echo "  principal-software-engineer:<skill>  (Claude Code plugin), or  <skill>  (skills folder)"
