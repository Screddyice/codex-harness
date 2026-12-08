#!/usr/bin/env bash
# Tests scripts/cloud-bootstrap.sh offline: a throwaway HOME, this repo as the Codex source, and a
# stand-in claude-code-harness whose managed-block.py and cloud-components.sh record their calls.
# The real block merging and components are tested in claude-code-harness.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
commit_all() { git -C "$1" -c user.email=test@example.invalid -c user.name=test commit -q "${@:2}"; }

codex_src="$tmp/codex-harness"
mkdir -p "$codex_src/examples"
cp "$repo/examples/AGENTS.md.global.example" "$codex_src/examples/"
git -C "$codex_src" init -q -b main
git -C "$codex_src" add -A
commit_all "$codex_src" -m codex

shared="$tmp/claude-code-harness"
mkdir -p "$shared/scripts"
cat > "$shared/scripts/managed-block.py" <<'PY'
import sys
from pathlib import Path
target, name, source = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(f"{name}\n{source.read_text()}")
PY
cat > "$shared/scripts/cloud-components.sh" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$HOME/components.log"
SH
git -C "$shared" init -q -b main
git -C "$shared" add -A
commit_all "$shared" -m shared

export HOME="$tmp/home"
mkdir -p "$HOME"
unset CODEX_HOME
export CODEX_HARNESS_REPO="$codex_src" CLOUD_SKILLS_REPO="$shared"

bash "$repo/scripts/cloud-bootstrap.sh" madr >"$tmp/out" 2>&1 || fail "bootstrap failed: $(cat "$tmp/out")"
agents="$HOME/.codex/AGENTS.md"
head -1 "$agents" | grep -qx 'codex-harness' || fail "block not named codex-harness"
grep -q 'Current harness workflow' "$agents" || fail "Codex global instructions missing"
grep -qx 'codex madr' "$HOME/components.log" || fail "components not run as codex with the extra skill"
grep -q 'Codex harness .* installed' "$tmp/out" || fail "no install line in the log"

# A second run reuses the clones.
bash "$repo/scripts/cloud-bootstrap.sh" >/dev/null 2>&1 || fail "second run failed"
[ "$(wc -l < "$HOME/components.log" | tr -d ' ')" -eq 2 ] || fail "components not run on the second pass"

# CODEX_HOME gets its own copy.
CODEX_HOME="$tmp/codex-home" bash "$repo/scripts/cloud-bootstrap.sh" >/dev/null 2>&1 || fail "CODEX_HOME run failed"
grep -q 'Current harness workflow' "$tmp/codex-home/AGENTS.md" || fail "CODEX_HOME not written"

# A failing components step fails the bootstrap.
printf '#!/usr/bin/env bash\nexit 1\n' > "$shared/scripts/cloud-components.sh"
commit_all "$shared" -am broken
if bash "$repo/scripts/cloud-bootstrap.sh" >/dev/null 2>&1; then
  fail "components failure was hidden"
fi

echo "OK test-cloud-bootstrap"
