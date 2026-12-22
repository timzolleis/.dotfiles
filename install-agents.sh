#!/usr/bin/env bash
# Install from this checkout. Network access is only needed to clone or update it.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
codex=${CODEX_HOME:-"$HOME/.codex"}
claude=${CLAUDE_CONFIG_DIR:-"$HOME/.claude"}
shared="$HOME/.agents/skills"
instructions="$root/home/.pi/agent/AGENTS.md"

link_agent_file() {
    local source=$1 target=$2
    if [[ -e "$target" || -L "$target" ]]; then
        if [[ ! "$target" -ef "$source" ]]; then
            echo "Conflict at $target. Move it aside or merge it with $source, then rerun." >&2
            exit 1
        fi
    elif [[ $phase == install ]]; then
        mkdir -p "$(dirname "$target")"
        ln -s "$source" "$target"
        [[ "$target" -ef "$source" ]]
    fi
}

# Check every destination before creating any links.
for phase in check install; do
    [[ -s "$instructions" ]] || { echo "Missing $instructions" >&2; exit 1; }
    link_agent_file "$instructions" "$codex/AGENTS.md"
    link_agent_file "$instructions" "$claude/CLAUDE.md"
    count=0
    for skill in "$root"/agents/.agents/skills/*; do
        [[ -s "$skill/SKILL.md" ]] || { echo "Missing $skill/SKILL.md" >&2; exit 1; }
        link_agent_file "$skill" "$shared/${skill##*/}"
        link_agent_file "$skill" "$claude/skills/${skill##*/}"
        count=$((count + 1))
    done
done
echo "Verified global instructions and $count shared skills for Codex and Claude Code."
