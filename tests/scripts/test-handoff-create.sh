#!/usr/bin/env bash
# Tests for the "Files to Read" section written by hooks/handoff-create
#
# Usage: ./test-handoff-create.sh
#
# Requires: bash, git

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/../../hooks/handoff-create"

PASSED=0
FAILED=0

pass() { echo "  ✅ $1"; PASSED=$((PASSED + 1)); }
fail() { echo "  ❌ $1"; FAILED=$((FAILED + 1)); }

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_SYSTEM=/dev/null
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

new_repo() {
  local repo="$WORK/$1"
  mkdir -p "$repo/docs/superpowers/plans" "$repo/docs/superpowers/specs"
  git -C "$repo" init -q -b main
  git -C "$repo" config user.email test@example.com
  git -C "$repo" config user.name test
  for i in 1 2 3 4 5; do
    echo x > "$repo/docs/superpowers/plans/plan-$i.md"
    echo x > "$repo/docs/superpowers/specs/spec-$i.md"
  done
  touch -t 202601010000 "$repo"/docs/superpowers/plans/*.md "$repo"/docs/superpowers/specs/*.md
  git -C "$repo" add -A
  git -C "$repo" commit -q -m base
  echo "$repo"
}

files_to_read() {
  local repo="$1"
  rm -rf "$repo/docs/handoffs"
  (cd "$repo" && bash "$HOOK" --trigger manual >/dev/null)
  sed -n '/^## Files to Read/,/^## Next Steps/p' "$repo"/docs/handoffs/*.md | grep '^- ' || true
}

echo ""
echo "=== Syntax ==="

if bash -n "$HOOK" 2>/dev/null; then
  pass "Hook parses without syntax errors"
else
  fail "Hook has syntax errors"
fi

echo ""
echo "=== Nothing touched ==="

repo="$(new_repo untouched)"
touch -t 202612010000 "$repo/docs/superpowers/plans/plan-2.md"
listed="$(files_to_read "$repo")"
if [ "$(echo "$listed" | wc -l | tr -d ' ')" = "3" ]; then
  pass "Lists three files, not all ten"
else
  fail "Expected three files, got: $listed"
fi
if echo "$listed" | head -1 | grep -q "plan-2.md"; then
  pass "Most recently modified file comes first"
else
  fail "plan-2.md should come first, got: $listed"
fi

echo ""
echo "=== Branch touched some docs ==="

repo="$(new_repo branch)"
git -C "$repo" checkout -q -b feature
echo y >> "$repo/docs/superpowers/specs/spec-4.md"
git -C "$repo" commit -q -am "touch spec"
echo y >> "$repo/docs/superpowers/plans/plan-1.md"
mkdir -p "$repo/docs/rubypowers/plans"
echo n > "$repo/docs/rubypowers/plans/new-plan.md"
git -C "$repo" mv docs/superpowers/plans/plan-3.md docs/superpowers/plans/plan-3-renamed.md
listed="$(files_to_read "$repo")"
expected="- \`docs/rubypowers/plans/new-plan.md\` (plan)
- \`docs/superpowers/plans/plan-1.md\` (plan)
- \`docs/superpowers/plans/plan-3-renamed.md\` (plan)
- \`docs/superpowers/specs/spec-4.md\` (spec)"
if [ "$listed" = "$expected" ]; then
  pass "Lists committed, modified, untracked and renamed docs only"
else
  fail "Unexpected list: $listed"
fi

echo ""
echo "=== Other cases ==="

repo="$(new_repo spaces)"
git -C "$repo" checkout -q -b feature
echo n > "$repo/docs/superpowers/specs/with space.md"
listed="$(files_to_read "$repo")"
if grep -q "with space.md" <<<"$listed"; then
  pass "File name with a space is listed"
else
  fail "File name with a space was dropped"
fi

mkdir -p "$WORK/empty"
git -C "$WORK/empty" init -q -b main
listed="$(files_to_read "$WORK/empty")"
if grep -q "no plan or spec files found" <<<"$listed"; then
  pass "Repo without docs folders says so"
else
  fail "Repo without docs folders did not say so"
fi

echo ""
echo "=== Summary ==="
echo "  Passed: $PASSED"
echo "  Failed: $FAILED"
echo ""

if [ $FAILED -gt 0 ]; then
  exit 1
fi
