#!/usr/bin/env bash
# Put the current Codex harness on a fresh cloud machine (Codex cloud, or the Codex CLI on a
# Cursor or Claude cloud box). Paste one line into the environment's setup script:
#
#   curl -fsSL https://raw.githubusercontent.com/Screddyice/codex-harness/main/scripts/cloud-bootstrap.sh | bash || echo "codex harness not installed"
#
# It clones this repo into ~/.local/share/codex-harness and writes
# examples/AGENTS.md.global.example into ~/.codex/AGENTS.md (and $CODEX_HOME/AGENTS.md when set)
# between <!-- codex-harness:managed:start --> and <!-- codex-harness:managed:end -->. Text
# outside the markers is kept, so a second run changes nothing.
#
# The pieces every harness shares come from claude-code-harness's scripts/cloud-components.sh,
# run as `codex`: /consult and operational-lessons in ~/.codex/skills and ~/.agents/skills,
# smart-agents' corpus_search server in ~/.codex/config.toml, and Token Monitor's token
# tracking, added as a Codex Stop hook. That script installs no Claude plugin for Codex.
# Skill names given as arguments are linked as well as /consult.
#
# CODEX_HARNESS_REPO / CODEX_HARNESS_REF and CLOUD_SKILLS_REPO / CLOUD_SKILLS_REF override where
# this repo and claude-code-harness come from (default: GitHub, main).
set -euo pipefail

clone() {
  # clone <url> <ref> <dir>: shallow clone, or bring an existing clone to the ref.
  local url="$1" ref="$2" dir="$3"
  if [ -d "$dir/.git" ] && git -C "$dir" fetch -q --depth 1 origin "$ref" 2>/dev/null \
      && git -C "$dir" checkout -q --detach FETCH_HEAD 2>/dev/null; then
    return 0
  fi
  rm -rf "$dir"
  mkdir -p "$(dirname "$dir")"
  git clone -q --depth 1 --branch "$ref" "$url" "$dir"
}

share="$HOME/.local/share"
codex_dir="$share/codex-harness"
shared_dir="$share/claude-code-harness"
clone "${CODEX_HARNESS_REPO:-https://github.com/Screddyice/codex-harness.git}" \
  "${CODEX_HARNESS_REF:-main}" "$codex_dir"
clone "${CLOUD_SKILLS_REPO:-https://github.com/Screddyice/claude-code-harness.git}" \
  "${CLOUD_SKILLS_REF:-main}" "$shared_dir"

targets=("$HOME/.codex/AGENTS.md")
if [ -n "${CODEX_HOME:-}" ] && [ "$CODEX_HOME" != "$HOME/.codex" ]; then
  targets+=("$CODEX_HOME/AGENTS.md")
fi
for target in "${targets[@]}"; do
  python3 "$shared_dir/scripts/managed-block.py" "$target" codex-harness \
    "$codex_dir/examples/AGENTS.md.global.example"
done

bash "$shared_dir/scripts/cloud-components.sh" codex "$@"
echo "cloud-bootstrap: Codex harness $(git -C "$codex_dir" rev-parse --short HEAD) installed"
