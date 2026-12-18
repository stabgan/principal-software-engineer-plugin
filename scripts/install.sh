#!/usr/bin/env bash
# Install the principal-software-engineer skills into a coding harness's folder.
# Usage: scripts/install.sh [--global] [--list] <target> [<target> ...]
# Targets and destinations: scripts/install.sh --list

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/skills"
AIDER="$ROOT/harnesses/aider/CONVENTIONS.md"
AGENTS_MD="$ROOT/harnesses/AGENTS.md"

# One target map: target|project path|global path|kind
# kind: dir = copy skills; aider = print --read; agents-md = copy AGENTS.md if absent
TARGETS=(
  'claude|.claude/skills|.claude/skills|dir'
  'agents|.agents/skills|.agents/skills|dir'
  'cursor|.cursor/skills|.cursor/skills|dir'
  'codex|.agents/skills|.agents/skills|dir'
  'gemini|.gemini/skills|.gemini/skills|dir'
  'copilot|.github/skills|.copilot/skills|dir'
  'windsurf|.windsurf/skills|.codeium/windsurf/skills|dir'
  'devin|.devin/skills|.config/devin/skills|dir'
  'cline|.cline/skills|.cline/skills|dir'
  'continue|.continue/skills|.continue/skills|dir'
  'opencode|.opencode/skills|.config/opencode/skills|dir'
  'aider|(--read CONVENTIONS.md)|(--read CONVENTIONS.md)|aider'
  'agents-md|AGENTS.md|-|agents-md'
)

usage() {
  sed -n '2,4p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

row_for() {
  local target="$1" row
  for row in "${TARGETS[@]}"; do
    if [ "${row%%|*}" = "$target" ]; then
      printf '%s\n' "$row"
      return 0
    fi
  done
  return 1
}

list_targets() {
  printf '%-10s  %-28s  %s\n' 'Target' 'Project path' 'Global path'
  printf '%-10s  %-28s  %s\n' '----------' '----------------------------' '--------------------------------'
  local row target project global_path kind shown
  for row in "${TARGETS[@]}"; do
    IFS='|' read -r target project global_path kind <<< "$row"
    case "$global_path" in
      '-') shown='-' ;;
      '('*) shown="$global_path" ;;
      *) shown="~/$global_path" ;;
    esac
    printf '%-10s  %-28s  %s\n' "$target" "$project" "$shown"
  done
}

dest_for() {
  local target="$1" global="$2" row project global_path kind base path
  row="$(row_for "$target")" || return 1
  IFS='|' read -r _ project global_path kind <<< "$row"
  if [ "$global" = 1 ]; then
    base="$HOME"; path="$global_path"
  else
    base="$PWD"; path="$project"
  fi
  [ "$path" = '-' ] && return 1
  printf '%s/%s\n' "$base" "$path"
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

installed=0
for target in "${targets[@]}"; do
  if ! row="$(row_for "$target")"; then
    echo "Unknown target: $target" >&2
    list_targets >&2
    exit 2
  fi
  IFS='|' read -r _ _ _ kind <<< "$row"
  case "$kind" in
    aider)
      echo "aider has no skills folder. Load the conventions file instead:"
      echo "  aider --read \"$AIDER\""
      echo "  # or inside a session:  /read \"$AIDER\""
      continue
      ;;
    agents-md)
      if [ "$global" = 1 ]; then
        echo "agents-md is project scope only" >&2
        exit 2
      fi
      dest="$PWD/AGENTS.md"
      if [ -e "$dest" ]; then
        echo "AGENTS.md already exists at $dest; not overwriting."
        echo "Merge $AGENTS_MD by hand if you want its rules alongside yours."
      else
        cp "$AGENTS_MD" "$dest"
        echo "Installed harnesses/AGENTS.md into $dest (agents-md)"
      fi
      continue
      ;;
  esac
  if ! dest="$(dest_for "$target" "$global")"; then
    echo "No destination for target: $target" >&2
    list_targets >&2
    exit 2
  fi
  mkdir -p "$dest"
  cp -R "$SRC/." "$dest/"
  installed=1
  echo "Installed $(ls -1 "$SRC" | wc -l | tr -d ' ') skills into $dest ($target)"
done

if [ "$installed" = 1 ]; then
  echo
  echo "Reload the harness or start a new session, then check its skill list for:"
  echo "  principal-software-engineer:<skill>  (Claude Code plugin), or  <skill>  (skills folder)"
fi
