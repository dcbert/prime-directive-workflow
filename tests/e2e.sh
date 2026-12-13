#!/usr/bin/env bash
# End-to-end test: installs the kit into a scratch workspace with a fake $HOME and checks the result.
# Touches nothing outside a temp dir. Usage: tests/e2e.sh   (exit 0 = all passed)
set -uo pipefail
src="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
unset CLAUDE_CONFIG_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
mkdir -p "$HOME"

pass=0 fail=0
check() { # check <description> <command...>
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then pass=$((pass + 1)); echo "  ok    $desc"
  else fail=$((fail + 1)); echo "  FAIL  $desc"; fi
}
check_not() { local desc="$1"; shift; if "$@" >/dev/null 2>&1; then fail=$((fail + 1)); echo "  FAIL  $desc"; else pass=$((pass + 1)); echo "  ok    $desc"; fi; }
contains() { grep -qF -- "$1" <<<"$2"; }
lacks() { ! grep -qF -- "$1" <<<"$2"; }

# Scratch kit (the repo copy gets workflow.env and build/, keep the real checkout clean).
kit="$tmp/kit"
mkdir -p "$kit"
(cd "$src" && tar --exclude=.git --exclude=build --exclude=workflow.env -cf - .) | tar -xf - -C "$kit"

ws="$tmp/ws"
mkdir -p "$ws"
for r in backend web legacy hooked; do
  git -C "$ws" init -q -b main "$r"
  git -C "$ws/$r" commit -q --allow-empty -m init
done
# 'hooked' already has its own commit-msg hook, to test chaining.
printf '#!/bin/sh\necho previous-hook-ran >&2\nexit 1\n' >"$ws/hooked/.git/hooks/commit-msg"
chmod +x "$ws/hooked/.git/hooks/commit-msg"
printf '#!/bin/sh\necho previous-pre-commit-ran >&2\nexit 0\n' >"$ws/hooked/.git/hooks/pre-commit"
chmod +x "$ws/hooked/.git/hooks/pre-commit"
# 'legacy' uses core.hooksPath.
mkdir -p "$ws/legacy-hooks"
git -C "$ws/legacy" config core.hooksPath "$ws/legacy-hooks"

cp "$kit/workflow.env.example" "$kit/workflow.env"
sed -i "s#^WORKSPACE_ROOT=.*#WORKSPACE_ROOT=\"$ws\"#" "$kit/workflow.env"
sed -i 's#^TRACKER_NAME=.*#TRACKER_NAME="Tom \& Jerry"#' "$kit/workflow.env"
sed -i 's#^  "web|web|my-org/web"#  "web|web|my-org/web"\n  "legacy|legacy|my-org/legacy"\n  "hooked|hooked|my-org/hooked"#' "$kit/workflow.env"
mem="$HOME/.claude/projects/$(printf '%s' "$ws" | sed 's/[^A-Za-z0-9]/-/g')/memory"

echo "Config and help"
check "root example equals examples/workflow.env.github" cmp "$src/workflow.env.example" "$src/examples/workflow.env.github"
check "example github defaults to PR" grep -q '^CHANGE_REQUEST="PR"' "$src/workflow.env.example"
for s in bin/install.sh bin/doctor.sh bin/render.sh bin/uninstall.sh hooks/install-hooks.sh scripts/mr-status.sh scripts/worktree-audit.sh; do
  check "$s --help" bash -c "'$kit/$s' --help | grep -qi usage"
done
check_not "install.sh rejects unknown option" "$kit/bin/install.sh" --nope

echo "Dry run"
out="$("$kit/bin/install.sh" 2>&1)"; rc=$?
check "dry run exits 0" test "$rc" -eq 0
check "dry run prints plan" contains "Dry run. Rerun with --apply" "$out"
check_not "dry run writes no AGENTS.md" test -e "$ws/AGENTS.md"
check_not "dry run writes no memory" test -e "$mem"
check_not "dry run links no hook" test -L "$ws/backend/.git/hooks/commit-msg"

echo "Apply"
out="$("$kit/bin/install.sh" --apply --user-settings 2>&1)"; rc=$?
check "apply exits 0" test "$rc" -eq 0
check "AGENTS.md written" test -f "$ws/AGENTS.md"
check "CLAUDE.md imports AGENTS.md" grep -q '^@AGENTS.md' "$ws/CLAUDE.md"
check "'&' survives rendering" grep -qF 'Tom & Jerry' "$ws/AGENTS.md"
check "no unresolved placeholders" bash -c "! grep -rqE '\{\{[A-Z_]+\}\}' '$ws/AGENTS.md' '$ws/.claude'"
check "skills installed" test -f "$ws/.claude/skills/ticket/SKILL.md"
check "installed layout: lib" test -f "$ws/agent-docs/lib/lib.sh"
check "installed layout: hook" test -x "$ws/agent-docs/hooks/commit-msg"
check "installed layout: scripts" test -x "$ws/agent-docs/scripts/worktree-audit.sh"
check "hook linked in backend" test -L "$ws/backend/.git/hooks/commit-msg"
check "pre-commit hook linked in backend" test -L "$ws/backend/.git/hooks/pre-commit"
check "installed layout: pre-commit hook" test -x "$ws/agent-docs/hooks/pre-commit"
check "old pre-commit hook kept for chaining" test -x "$ws/hooked/.git/hooks/pre-commit.before-workflow"
check "hook linked in core.hooksPath dir" test -L "$ws/legacy-hooks/commit-msg"
check_not "nothing written to default hooks dir when core.hooksPath is set" test -e "$ws/legacy/.git/hooks/commit-msg"
check "old hook kept for chaining" test -x "$ws/hooked/.git/hooks/commit-msg.before-workflow"
check "autoSetupMerge=false" test "$(git -C "$ws/backend" config branch.autoSetupMerge)" = false
check "memory seeds written" test -f "$mem/feedback_no_coauthor_trailer.md"
check "memory index written" grep -q 'Destructive commands' "$mem/MEMORY.md"
check "settings.json attribution off" jq -e '.attribution.commit == "" and .attribution.pr == ""' "$HOME/.claude/settings.json"
check "one timestamped settings backup" test "$(find "$HOME/.claude" -name 'settings.json.bak-workflow-*' | wc -l)" -eq 1

echo "Idempotency"
out="$("$kit/bin/install.sh" --apply --user-settings 2>&1)"; rc=$?
check "second apply exits 0" test "$rc" -eq 0
check "second apply has no DIFFERS" lacks "DIFFERS" "$out"
check "second apply creates nothing" lacks "  create " "$out"
check "no second settings backup" test "$(find "$HOME/.claude" -name 'settings.json.bak-workflow-*' | wc -l)" -eq 1
check "hook still a symlink, no double backup" bash -c "test -L '$ws/backend/.git/hooks/commit-msg' && ! test -e '$ws/backend/.git/hooks/commit-msg.before-workflow'"
echo '{"theme":"dark"}' >"$HOME/.claude/settings.json"
"$kit/bin/install.sh" --apply --user-settings >/dev/null 2>&1
check "settings merge keeps other keys" jq -e '.theme == "dark" and .attribution.commit == ""' "$HOME/.claude/settings.json"
check "backup holds the original settings" bash -c "grep -l '\"theme\"' '$HOME'/.claude/settings.json.bak-workflow-* | head -1 | xargs jq -e '.attribution == null'"

echo "Existing file is never overwritten"
echo "mine" >>"$ws/AGENTS.md"
out="$("$kit/bin/install.sh" --apply 2>&1)"
check "differing AGENTS.md reported" contains "DIFFERS $ws/AGENTS.md" "$out"
check "AGENTS.md.new written" test -f "$ws/AGENTS.md.new"
check "user edit preserved" grep -q '^mine$' "$ws/AGENTS.md"

echo "commit-msg hook"
hook_try() { # hook_try <repo> <branch> <message>
  git -C "$ws/$1" switch -q -C "$2" 2>/dev/null
  printf '%s\n' "$3" >"$tmp/msg"
  (cd "$ws/$1" && .git/hooks/commit-msg "$tmp/msg")
}
check "accepts valid subject" hook_try backend feature/GH-12 'feat(GH-12): add thing'
check "accepts merge commits" hook_try backend feature/GH-12 'Merge branch x'
check_not "rejects trailing period" hook_try backend feature/GH-12 'feat(GH-12): add thing.'
check_not "rejects uppercase subject" hook_try backend feature/GH-12 'feat(GH-12): Add thing'
check_not "rejects unknown type" hook_try backend feature/GH-12 'wibble(GH-12): add thing'
check_not "rejects wrong scope for branch" hook_try backend feature/GH-12 'feat(GH-99): add thing'
check_not "rejects type that differs from branch prefix" hook_try backend fix/GH-13 'feat(GH-13): add thing'
check_not "rejects missing scope on ticket branch" hook_try backend feature/GH-12 'feat: add thing'
check_not "rejects Co-Authored-By trailer" hook_try backend feature/GH-12 $'feat(GH-12): add thing\n\nCo-Authored-By: x <x@y.z>'
check "accepts scope-less subject on plain branch" hook_try backend main 'docs: update readme'
check "accepts unicode lowercase subject" hook_try backend feature/GH-12 'feat(GH-12): éclair'
check "accepts CRLF line ending on a valid subject" hook_try backend feature/GH-12 $'feat(GH-12): add thing\r'
check_not "CRLF cannot bypass the trailing-period rule" hook_try backend feature/GH-12 $'feat(GH-12): add thing.\r'
check_not "trailing space cannot bypass the trailing-period rule" hook_try backend feature/GH-12 'feat(GH-12): add thing. '
if locale -a 2>/dev/null | grep -qiE '^(C|en_US)\.utf-?8$'; then
  check_not "rejects unicode uppercase subject" hook_try backend feature/GH-12 'feat(GH-12): Éclair'
fi
check "accepts git's merge subject" hook_try backend feature/GH-12 "Merge branch 'x' into 'y'"
check "accepts pull request merge subject" hook_try backend feature/GH-12 'Merge pull request #4 from a/b'
check "accepts git's revert subject" hook_try backend feature/GH-12 'Revert "feat(GH-12): add thing"'
check "accepts fixup! subject" hook_try backend feature/GH-12 'fixup! feat(GH-12): add thing'
check "accepts wip: subject (documented escape hatch)" hook_try backend feature/GH-12 'wip: spike'
check_not "'Merge the things' is not a merge commit" hook_try backend feature/GH-12 'Merge the things'
check_not "'Revert it' is not a git revert subject" hook_try backend feature/GH-12 'Revert it'
check_not "Co-Authored-By still rejected on a merge subject" hook_try backend feature/GH-12 $'Merge branch x\n\nCo-Authored-By: x <x@y.z>'
check_not "chained previous hook can still reject" hook_try hooked main 'docs: fine'
check "chained previous hook ran" bash -c "printf 'docs: fine\n' >'$tmp/msg'; cd '$ws/hooked' && .git/hooks/commit-msg '$tmp/msg' 2>&1 | grep -q previous-hook-ran"
check_not "chain is not reached when ours rejects" bash -c "printf 'Bad.\n' >'$tmp/msg'; cd '$ws/hooked' && .git/hooks/commit-msg '$tmp/msg' 2>&1 | grep -q previous-hook-ran"
check "accepts leading blank lines before a valid subject" hook_try backend feature/GH-12 $'\n\n  \nfeat(GH-12): add thing'
check "accepts leading comment lines before a valid subject" hook_try backend feature/GH-12 $'# Please enter\n\nfeat(GH-12): add thing'
check_not "rejects an empty message" hook_try backend feature/GH-12 $'\n\n# only comments'
git -C "$ws/backend" config core.commentChar ';'
check "core.commentChar ';' is skipped" hook_try backend feature/GH-12 $';note\n\nfeat(GH-12): add thing'
check_not "with core.commentChar ';' a '#' line is the subject" hook_try backend feature/GH-12 $'# note\nfeat(GH-12): add thing'
git -C "$ws/backend" config core.commentChar auto
check "core.commentChar auto is treated as '#'" hook_try backend feature/GH-12 $'# note\nfeat(GH-12): add thing'
git -C "$ws/backend" config --unset core.commentChar
git -C "$ws/backend" switch -q main

echo "pre-commit hook"
# Real-looking values are split so this file does not trip the hook it tests.
bech32="bc1q""w508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4"
legacy="1A1zP1eP5QGe""fi2DMPTfTL5SLmv7DivfNa"
mac="e0:e1:a9"":3f:85:23"
pre_try() { # pre_try <repo> <file> <content>: stage one file, run the hook, unstage
  local repo="$ws/$1" rc
  mkdir -p "$(dirname "$repo/$2")"
  printf '%s\n' "$3" >"$repo/$2"
  git -C "$repo" add -- "$2"
  (cd "$repo" && .git/hooks/pre-commit) >"$tmp/pre.out" 2>&1; rc=$?
  git -C "$repo" rm -q --cached -- "$2"; rm -f "$repo/$2"
  return "$rc"
}
pre_blocks() { # pre_blocks <expected output> <pre_try args...>: exit 1 and the expected line
  ! pre_try "${@:2}" && grep -qF "$1" "$tmp/pre.out"
}
check "pre-commit passes clean lines" pre_try backend clean.txt 'nothing to see'
check "pre-commit blocks a bech32 address, names file:line" pre_blocks "pool.json:1: bitcoin-bech32: $bech32" backend pool.json "{\"user\": \"$bech32.worker\"}"
check "pre-commit blocks an uppercase bech32 address" pre_blocks "bitcoin-bech32" backend up.txt "${bech32^^}"
check "pre-commit blocks a legacy address" pre_blocks "notes.md:1: bitcoin-legacy: $legacy" backend notes.md "pay to $legacy please"
check "pre-commit blocks a MAC address" pre_blocks "reply.json:1: mac: $mac" backend reply.json "{\"MAC\": \"$mac\"}"
check "pre-commit counts lines in a hunk" pre_blocks "multi.txt:3: mac" backend multi.txt "$(printf 'a\nb\n%s' "$mac")"
check "pre-commit reads a reply that ends in a NUL byte" pre_blocks "nul.raw:1: bitcoin-bech32" backend nul.raw "$(printf '{"User":"%s"}' "$bech32")"$'\x01'
printf '{"User":"%s"}\0' "$bech32" >"$ws/backend/nul2.raw"; git -C "$ws/backend" add nul2.raw
(cd "$ws/backend" && .git/hooks/pre-commit) >"$tmp/pre.out" 2>&1; rc=$?
check "pre-commit scans a file git calls binary (exit 1)" test "$rc" -eq 1
check "pre-commit scans a file git calls binary (names it)" grep -qF "nul2.raw:1: bitcoin-bech32: $bech32" "$tmp/pre.out"
git -C "$ws/backend" rm -q --cached nul2.raw; rm -f "$ws/backend/nul2.raw"
check "pre-commit reports a non-ASCII file name with a space" pre_blocks "dir/café reply.json:1: mac" backend "dir/café reply.json" "$mac"
git -C "$ws/backend" config diff.mnemonicPrefix true; git -C "$ws/backend" config diff.noprefix true
check "pre-commit still blocks with diff.mnemonicPrefix and diff.noprefix" pre_blocks "mac" backend reply.json "$mac"
git -C "$ws/backend" config --unset diff.mnemonicPrefix; git -C "$ws/backend" config --unset diff.noprefix
check "pre-commit allows an 'example' placeholder" pre_try backend fx.json '{"user": "bc1qexampleaddress0000000000000000000000000"}'
check "pre-commit allows a repeated-digit MAC" pre_try backend fx.json '{"mac": "00:11:22:33:44:55", "b": "AA:BB:CC:DD:EE:FF"}'
check "pre-commit allows the all-zero MAC" pre_try backend fx.json '00-00-00-00-00-00'
check "pre-commit ignores a plain 30-char word" pre_try backend words.txt '1abcdefghjkmnpqrstuvwxyzabcdef'
check "pre-commit skips images by extension" pre_try backend logo.png "$mac"
check "lock files: legacy look-alikes are not checked" pre_try backend package-lock.json "\"integrity\": \"$legacy\""
check "lock files: bech32 is still checked" pre_blocks "bitcoin-bech32" backend Cargo.lock "user = \"$bech32\""
check "base64 run: a legacy look-alike inside it passes" pre_try backend img.svg "data:image/png;base64,$(printf 'A%.0s' {1..130})/$legacy/AAAA"
check "base64 run: a real legacy address outside it on the same line is blocked" pre_blocks "bitcoin-legacy: $legacy" backend one.json "{\"img\": \"$(printf 'A%.0s' {1..200})\", \"payout\": \"$legacy\"}"
printf '# sample values\r\n%s  \r\n' "$bech32" >"$ws/backend/.scrub-allow"
check ".scrub-allow allows a listed value (CRLF, trailing space, comment)" pre_try backend pool.json "{\"user\": \"$bech32\"}"
check_not ".scrub-allow does not allow other values" pre_try backend reply.json "$mac"
printf 'e0:e1\n' >"$ws/backend/.scrub-allow"
check ".scrub-allow entries match the whole value, not a part" pre_blocks "mac: $mac" backend reply.json "$mac"
rm -f "$ws/backend/.scrub-allow"
printf 'old %s\n' "$legacy" >"$ws/backend/old.txt"; git -C "$ws/backend" add old.txt; git -C "$ws/backend" commit -q --no-verify -m "docs: old"
printf 'old %s\nnew line\n' "$legacy" >"$ws/backend/old.txt"; git -C "$ws/backend" add old.txt
check "pre-commit checks only added lines" bash -c "cd '$ws/backend' && .git/hooks/pre-commit"
git -C "$ws/backend" reset -q --hard HEAD
ln -s old.txt "$ws/backend/link.txt"; git -C "$ws/backend" add link.txt; git -C "$ws/backend" commit -q --no-verify -m "docs: link"
rm "$ws/backend/link.txt"; printf '%s\n' "$mac" >"$ws/backend/link.txt"; git -C "$ws/backend" add link.txt
check "pre-commit checks a symlink turned into a file" bash -c "cd '$ws/backend' && ! .git/hooks/pre-commit 2>/dev/null"
git -C "$ws/backend" reset -q --hard HEAD
check "chained previous pre-commit hook ran" bash -c "cd '$ws/hooked' && .git/hooks/pre-commit 2>&1 | grep -q previous-pre-commit-ran"
printf '%s\n' "$mac" >"$ws/hooked/m.txt"; git -C "$ws/hooked" add m.txt
(cd "$ws/hooked" && .git/hooks/pre-commit) >"$tmp/pre.out" 2>&1; rc=$?
check "chained pre-commit hook: ours blocks with exit 1" test "$rc" -eq 1
check "chained pre-commit hook: previous not reached when ours blocks" lacks "previous-pre-commit-ran" "$(cat "$tmp/pre.out")"
git -C "$ws/hooked" rm -q --cached m.txt; rm -f "$ws/hooked/m.txt"
rm "$ws/web/.git/hooks/pre-commit"
check "doctor reports a missing pre-commit link (upgrade from commit-msg only)" bash -c "'$kit/bin/doctor.sh' 2>&1 | grep -q 'web pre-commit hook not linked'"
"$ws/agent-docs/hooks/install-hooks.sh" >/dev/null 2>&1
check "rerunning install-hooks.sh links pre-commit" test -L "$ws/web/.git/hooks/pre-commit"

echo "Scripts"
out="$("$ws/agent-docs/scripts/worktree-audit.sh" 2>&1)"
check "worktree-audit lists main checkout" contains "MAIN" "$out"

echo "Doctor"
out="$("$kit/bin/doctor.sh" 2>&1)"; rc=$?
check "doctor fails while AGENT:FILL blocks remain" test "$rc" -ne 0
check "doctor names the unfilled file" contains "unfilled: AGENTS.md" "$out"
check "doctor flags pending .new file" contains "AGENTS.md.new" "$out"
rm -f "$ws/AGENTS.md.new"
sed -i 's/<!-- AGENT:FILL[^>]*-->/filled/' "$ws/AGENTS.md"
out="$("$kit/bin/doctor.sh" 2>&1)"; rc=$?
check "doctor exits 0 once filled" test "$rc" -eq 0
check "doctor last line is OK" test "$(tail -n1 <<<"$out")" = OK
mkdir -p "$ws/.claude/skills/ticket" && touch "$ws/.claude/skills/ticket/SKILL.md.new"
check_not "doctor finds nested .new files" "$kit/bin/doctor.sh"
rm -f "$ws/.claude/skills/ticket/SKILL.md.new"

echo "Validation"
cp "$kit/workflow.env" "$tmp/good.env"
sed -i 's#^TICKET_KEY=.*#TICKET_KEY="a|b"#' "$kit/workflow.env"
check_not "bad TICKET_KEY is rejected" "$kit/bin/render.sh"
cp "$tmp/good.env" "$kit/workflow.env"

echo "Uninstall"
out="$("$kit/bin/uninstall.sh" 2>&1)"; rc=$?
check "uninstall dry run exits 0" test "$rc" -eq 0
check "uninstall dry run removes nothing" test -L "$ws/backend/.git/hooks/commit-msg"
out="$("$kit/bin/uninstall.sh" --apply 2>&1)"; rc=$?
check "uninstall --apply exits 0" test "$rc" -eq 0
check "hook unlinked" bash -c "! test -e '$ws/backend/.git/hooks/commit-msg'"
check "pre-commit hook unlinked" bash -c "! test -e '$ws/backend/.git/hooks/pre-commit'"
check "previous pre-commit hook restored" bash -c "grep -q previous-pre-commit-ran '$ws/hooked/.git/hooks/pre-commit'"
check "hook unlinked in core.hooksPath dir" bash -c "! test -e '$ws/legacy-hooks/commit-msg'"
check "previous hook restored" bash -c "grep -q previous-hook-ran '$ws/hooked/.git/hooks/commit-msg'"
check "autoSetupMerge unset" bash -c "! git -C '$ws/backend' config branch.autoSetupMerge"
check "agent-docs removed" bash -c "! test -e '$ws/agent-docs'"
check "unmodified skill removed" bash -c "! test -e '$ws/.claude/skills/ticket/SKILL.md'"
check "edited AGENTS.md kept" test -f "$ws/AGENTS.md"
check "uninstall lists kept files" contains "AGENTS.md" "$out"
check "memory seed removed" bash -c "! test -e '$mem/feedback_no_coauthor_trailer.md'"

check "claude-only memory index removed" bash -c "! test -e '$mem/MEMORY.md'"
check_not "claude-only AGENTS.md has no portable memory section" grep -q 'agent-docs/memory' "$ws/AGENTS.md"

# ---------------------------------------------------------------------------------------
# Agent targets: codex, opencode, grok (and claude alongside).
# ---------------------------------------------------------------------------------------
new_ws() { # new_ws <dir> <targets>: fresh workspace with two repos and a matching workflow.env
  rm -rf "$1"; mkdir -p "$1"
  local r
  for r in backend web; do
    git -C "$1" init -q -b main "$r"
    git -C "$1/$r" commit -q --allow-empty -m init
  done
  cp "$kit/workflow.env.example" "$kit/workflow.env"
  sed -i "s#^WORKSPACE_ROOT=.*#WORKSPACE_ROOT=\"$1\"#" "$kit/workflow.env"
  sed -i "s#^AGENT_TARGETS=.*#AGENT_TARGETS=\"$2\"#" "$kit/workflow.env"
}
fill() { sed -i 's/<!-- AGENT:FILL[^>]*-->/filled/' "$1/AGENTS.md"; }
skills=(explain-the-number mr-babysit ticket worktree-cleanup)
agents=(implementer repo-scout reviewer)

echo "Targets: validation"
check "example sets AGENT_TARGETS=claude" grep -q '^AGENT_TARGETS="claude"' "$src/workflow.env.example"
new_ws "$tmp/ws-bad" "claude,cursor"
check_not "unknown target rejected" "$kit/bin/render.sh"
new_ws "$tmp/ws-bad" "claude, codex"
check_not "target list with spaces rejected" "$kit/bin/render.sh"
new_ws "$tmp/ws-bad" "codex"
sed -i '/^AGENT_TARGETS=/d' "$kit/workflow.env"
out="$("$kit/bin/render.sh" 2>&1)"
check "missing AGENT_TARGETS defaults to claude" contains "targets: claude)" "$out"

echo "Targets: all five"
all="$tmp/ws-all"
new_ws "$all" "claude,codex,opencode,grok,hermes"
out="$("$kit/bin/install.sh" 2>&1)"; rc=$?
check "dry run exits 0" test "$rc" -eq 0
check_not "dry run writes nothing" test -e "$all/AGENTS.md"
check "dry run lists codex agents" contains "$all/.codex/agents/reviewer.toml" "$out"
out="$("$kit/bin/install.sh" --apply 2>&1)"; rc=$?
check "apply exits 0" test "$rc" -eq 0
for sk in "${skills[@]}"; do
  check "claude skill $sk" test -f "$all/.claude/skills/$sk/SKILL.md"
  check "codex skill $sk (.agents/skills)" test -f "$all/.agents/skills/$sk/SKILL.md"
  check "opencode skill $sk" test -f "$all/.opencode/skills/$sk/SKILL.md"
  check "grok skill $sk" test -f "$all/.grok/skills/$sk/SKILL.md"
  check "portable skill $sk has quoted name" grep -qx "name: \"$sk\"" "$all/.grok/skills/$sk/SKILL.md"
done
for a in "${agents[@]}"; do
  check "claude agent $a" test -f "$all/.claude/agents/$a.md"
  check "codex agent $a.toml" grep -q "^name = \"$a\"" "$all/.codex/agents/$a.toml"
  check "codex agent $a has developer_instructions" grep -q '^developer_instructions = "' "$all/.codex/agents/$a.toml"
  check "opencode agent $a is a subagent" grep -qx 'mode: subagent' "$all/.opencode/agents/$a.md"
  check "grok agent $a" grep -qx "name: \"$a\"" "$all/.grok/agents/$a.md"
  check_not "grok agent $a has no Claude model alias" grep -q '^model:' "$all/.grok/agents/$a.md"
  check_not "opencode agent $a has no Claude model alias" grep -q '^model:' "$all/.opencode/agents/$a.md"
done
check "opencode reviewer has edit denied" grep -q '^  edit: deny' "$all/.opencode/agents/reviewer.md"
check_not "opencode implementer can edit" grep -q 'edit: deny' "$all/.opencode/agents/implementer.md"
check "codex repo-scout told it is inspection-only" grep -q 'Inspection-only role' "$all/.codex/agents/repo-scout.toml"
check "grok reviewer keeps its tool list" grep -qx 'tools: Read, Grep, Glob, Bash' "$all/.grok/agents/reviewer.md"
check "codex TOML parses" bash -c "command -v python3 >/dev/null || exit 0; python3 -c 'import sys,tomllib; [tomllib.load(open(f,\"rb\")) for f in sys.argv[1:]]' '$all'/.codex/agents/*.toml"
check "CLAUDE.md written with claude in targets" test -f "$all/CLAUDE.md"
# Agent Skills validator (https://agentskills.io): every rendered skill, for every target.
# Looks for `agentskills` (pip install skills-ref) on PATH, in $SKILLS_REF_BIN, or in the /tmp/sr venv.
# Skipped when it is not installed, unless REQUIRE_SKILLS_VALIDATOR=1 (CI sets it).
skills_validator="${SKILLS_REF_BIN:-$(command -v agentskills || true)}"
[[ -x "$skills_validator" ]] || skills_validator=/tmp/sr/bin/agentskills
if [[ -x "$skills_validator" ]]; then
  for root in .claude .agents .opencode .grok .hermes; do
    for sk in "${skills[@]}"; do
      check "agentskills validate $root/skills/$sk" "$skills_validator" validate "$all/$root/skills/$sk"
    done
  done
  for a in "${agents[@]}"; do
    check "agentskills validate .hermes/skills/$a (role skill)" "$skills_validator" validate "$all/.hermes/skills/$a"
  done
  mkdir -p "$tmp/badskill/bad"
  printf -- '---\nname: bad\ndescription: x\ncompatibility: %s\n---\n' "$(printf 'x%.0s' $(seq 1 501))" >"$tmp/badskill/bad/SKILL.md"
  check_not "the validator does reject a 501-character compatibility" "$skills_validator" validate "$tmp/badskill/bad"
elif [[ "${REQUIRE_SKILLS_VALIDATOR:-0}" == 1 ]]; then
  fail=$((fail + 1)); echo "  FAIL  agentskills validator not installed (pip install skills-ref)"
else
  echo "  skip  agentskills validator not installed (pip install skills-ref)"
fi
check "skill templates carry license, compatibility and metadata" bash -c "for f in '$kit'/templates/skills/*/SKILL.md; do grep -q '^license: MIT' \$f && grep -q '^compatibility: ' \$f && grep -q '^metadata:' \$f || exit 1; done"
check "codex skill keeps the new fields, quoted" grep -qx 'license: "MIT"' "$all/.agents/skills/ticket/SKILL.md"
check "codex skill keeps metadata as strings" grep -qx '  version: "1.0"' "$all/.agents/skills/ticket/SKILL.md"
check "compatibility is at most 500 characters" bash -c "for f in '$kit'/templates/skills/*/SKILL.md; do awk '/^compatibility: /{ if (length(\$0) - 15 > 500) exit 1 }' \$f || exit 1; done"
check "portable memory seeded" test -f "$all/agent-docs/memory/feedback_no_coauthor_trailer.md"
check "portable memory index" grep -q 'Destructive commands' "$all/agent-docs/memory/MEMORY.md"
check "AGENTS.md points at portable memory" grep -q 'agent-docs/memory/MEMORY.md' "$all/AGENTS.md"
check "AGENTS.md mentions Claude memory copy" grep -q 'Claude Code also keeps' "$all/AGENTS.md"
check "claude memory seeded too" test -f "$HOME/.claude/projects/$(printf '%s' "$all" | sed 's/[^A-Za-z0-9]/-/g')/memory/MEMORY.md"
for sk in "${skills[@]}" "${agents[@]}"; do
  check "hermes skill $sk" test -f "$all/.hermes/skills/$sk/SKILL.md"
done
check "hermes target adds no agent definition files" bash -c "! test -e '$all/.hermes/agents' && ! test -e '$all/.hermes.md'"
check "hermes skill keeps the new fields, quoted" grep -qx 'license: "MIT"' "$all/.hermes/skills/ticket/SKILL.md"
check "hermes role skill tells the agent to call delegate_task" grep -q 'delegate_task(' "$all/.hermes/skills/reviewer/SKILL.md"
check "hermes role skill carries the role brief" grep -q 'You are an independent reviewer' "$all/.hermes/skills/reviewer/SKILL.md"
check "hermes skills have placeholders resolved" bash -c "! grep -rq '{{' '$all/.hermes'"
check "hermes reviewer says inspection-only is not a sandbox" grep -q 'not a sandbox' "$all/.hermes/skills/reviewer/SKILL.md"
check "hermes implementer is not described as inspection-only" bash -c "! grep -q 'not a sandbox' '$all/.hermes/skills/implementer/SKILL.md'"
check "hermes role skill description starts with the delegation hint" grep -q '^description: "Delegate to the repo-scout role' "$all/.hermes/skills/repo-scout/SKILL.md"
check_not "the kit does not create ~/.hermes" test -e "$HOME/.hermes"
check "AGENTS.md is shared, not copied for hermes" bash -c "! test -e '$all/.hermes/AGENTS.md' && test -f '$all/AGENTS.md'"

out="$("$kit/bin/install.sh" --apply 2>&1)"
check "second apply has no DIFFERS" lacks "DIFFERS" "$out"
check "second apply creates nothing" lacks "  create " "$out"
echo "edited" >>"$all/.codex/agents/reviewer.toml"
out="$("$kit/bin/install.sh" --apply 2>&1)"
check "edited codex agent gets a .new, not overwritten" bash -c "test -f '$all/.codex/agents/reviewer.toml.new' && grep -q '^edited$' '$all/.codex/agents/reviewer.toml'"
out="$("$kit/bin/doctor.sh" 2>&1)"
check "doctor flags codex .new file" contains "merge and delete: .codex/agents/reviewer.toml.new" "$out"
mv "$all/.codex/agents/reviewer.toml.new" "$all/.codex/agents/reviewer.toml"
fill "$all"
out="$("$kit/bin/doctor.sh" 2>&1)"; rc=$?
check "doctor OK for all targets" test "$rc" -eq 0
check "doctor checked grok files" contains "ok    .grok/agents/reviewer.md" "$out"
rm "$all/.opencode/agents/reviewer.md"
check_not "doctor fails on a missing opencode agent" "$kit/bin/doctor.sh"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
out="$("$kit/bin/uninstall.sh" --apply 2>&1)"; rc=$?
check "uninstall exits 0" test "$rc" -eq 0
for d in .codex .agents .opencode .grok .hermes agent-docs; do
  check "uninstall removed $d" bash -c "! test -e '$all/$d'"
done
check "uninstall keeps filled AGENTS.md" test -f "$all/AGENTS.md"
check "uninstall keeps CLAUDE.md while AGENTS.md stays" test -f "$all/CLAUDE.md"

echo "Targets: hermes"
hw="$tmp/ws-hermes"
new_ws "$hw" "hermes"
out="$("$kit/bin/install.sh" --apply --user-settings 2>&1)"; rc=$?
check "hermes-only apply exits 0" test "$rc" -eq 0
check "hermes-only install prints the external_dirs line" contains "        - $hw/.hermes/skills" "$out"
check "hermes-only install says it never edits ~/.hermes" contains "never edits your ~/.hermes config" "$out"
check "hermes-only install mentions hermes skills trust" contains "hermes skills trust $hw" "$out"
check "hermes-only install warns about AGENT:FILL comments" contains "AGENT:FILL comment" "$out"
check "--user-settings stays Claude-only" contains "only applies to Claude Code" "$out"
check_not "hermes-only: no .claude, CLAUDE.md, .agents, .codex, .opencode, .grok" bash -c "cd '$hw' && test -e .claude -o -e CLAUDE.md -o -e .agents -o -e .codex -o -e .opencode -o -e .grok"
check_not "hermes-only: still no ~/.hermes" test -e "$HOME/.hermes"
check "hermes-only: portable memory seeded" test -f "$hw/agent-docs/memory/MEMORY.md"
check "hermes-only: AGENTS.md has no Claude note" bash -c "grep -q 'agent-docs/memory/MEMORY.md' '$hw/AGENTS.md' && ! grep -q 'Claude Code also keeps' '$hw/AGENTS.md'"
out="$("$kit/bin/doctor.sh" 2>&1)"; rc=$?
check "doctor fails while AGENT:FILL is unfilled" test "$rc" -ne 0
check "doctor warns that Hermes would block AGENTS.md" contains "HTML comment Hermes treats as prompt injection" "$out"
fill "$hw"
out="$("$kit/bin/doctor.sh" 2>&1)"; rc=$?
check "doctor OK for hermes only (warnings allowed)" test "$rc" -eq 0
check "doctor warns about external_dirs for a non-git workspace" contains "skills.external_dirs: [$hw/.hermes/skills]" "$out"
mkdir -p "$tmp/hermes-home"
printf 'skills:\n  external_dirs:\n    - %s/.hermes/skills\n' "$hw" >"$tmp/hermes-home/config.yaml"
out="$(HERMES_HOME="$tmp/hermes-home" "$kit/bin/doctor.sh" 2>&1)"
check "doctor is happy once external_dirs lists the folder" contains "ok    $hw/.hermes/skills is in skills.external_dirs" "$out"
check_not "no external_dirs warning then" contains "skips .hermes/skills" "$out"
git init -q "$hw"
out="$("$kit/bin/doctor.sh" 2>&1)"
check "doctor says to trust a git workspace" contains "hermes skills trust $hw" "$out"
rm -rf "$hw/.git"
out="$("$kit/bin/uninstall.sh" --apply 2>&1)"; rc=$?
check "hermes uninstall exits 0" test "$rc" -eq 0
check "hermes uninstall removed .hermes" bash -c "! test -e '$hw/.hermes'"
check "hermes uninstall removed agent-docs" bash -c "! test -e '$hw/agent-docs'"
check "hermes uninstall keeps the filled AGENTS.md" test -f "$hw/AGENTS.md"
new_ws "$tmp/ws-hnew" "hermes"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
echo "tuned" >>"$tmp/ws-hnew/.hermes/skills/ticket/SKILL.md"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
out="$("$kit/bin/uninstall.sh" 2>&1)"
check "uninstall lists a leftover .new file under .hermes" contains "$tmp/ws-hnew/.hermes/skills/ticket/SKILL.md.new" "$out"
new_ws "$hw" "hermes"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
echo "tuned" >>"$hw/.hermes/skills/ticket/SKILL.md"
out="$("$kit/bin/uninstall.sh" --apply 2>&1)"
check "uninstall keeps an edited hermes skill" contains "KEEP    $hw/.hermes/skills/ticket/SKILL.md (modified)" "$out"
check "uninstall removed the untouched hermes skills" bash -c "! test -e '$hw/.hermes/skills/reviewer'"

echo "Claude-only render is unaffected by the hermes target"
new_ws "$tmp/ws-conly" "claude"
"$kit/bin/render.sh" >/dev/null
check "claude-only render has no .hermes" bash -c "! test -e '$kit/build/workspace/.hermes'"
check "claude-only AGENTS.md has no memory section" bash -c "! grep -q '## Memory' '$kit/build/workspace/AGENTS.md'"
check "claude-only render writes only .claude and shared files" bash -c "cd '$kit/build/workspace' && [ -z \"\$(ls -A | grep -vxE '\.claude|AGENTS\.md|agent-docs')\" ]"

echo "Targets: codex only"
cx="$tmp/ws-codex"
new_ws "$cx" "codex"
out="$("$kit/bin/install.sh" --apply --user-settings 2>&1)"; rc=$?
check "apply exits 0" test "$rc" -eq 0
check "--user-settings skipped without claude" contains "only applies to Claude Code" "$out"
check_not "no .claude dir" test -e "$cx/.claude"
check_not "no CLAUDE.md" test -e "$cx/CLAUDE.md"
check_not "no opencode or grok files" bash -c "test -e '$cx/.opencode' || test -e '$cx/.grok'"
check "codex files present" test -f "$cx/.codex/agents/implementer.toml"
check "AGENTS.md has memory section without Claude note" bash -c "grep -q 'agent-docs/memory/MEMORY.md' '$cx/AGENTS.md' && ! grep -q 'Claude Code also keeps' '$cx/AGENTS.md'"
check_not "no Claude memory for codex-only" test -e "$HOME/.claude/projects/$(printf '%s' "$cx" | sed 's/[^A-Za-z0-9]/-/g')"
fill "$cx"
check "doctor OK for codex only" "$kit/bin/doctor.sh"

echo "Targets: switching"
sed -i 's#^AGENT_TARGETS=.*#AGENT_TARGETS="claude"#' "$kit/workflow.env"
out="$("$kit/bin/uninstall.sh" --apply 2>&1)"
check "uninstall with claude config still removes codex files" bash -c "! test -e '$cx/.codex' && ! test -e '$cx/.agents'"
check "uninstall removed portable memory" bash -c "! test -e '$cx/agent-docs/memory'"
check "uninstall keeps workflow.env that no longer matches the kit" contains "KEEP    $cx/agent-docs/workflow.env" "$out"
op="$tmp/ws-opencode"
new_ws "$op" "opencode,grok"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
out="$("$kit/bin/uninstall.sh" --apply 2>&1)"
check "untouched non-claude AGENTS.md removed" bash -c "! test -e '$op/AGENTS.md'"
check "workspace root itself kept" test -d "$op"

# ---------------------------------------------------------------------------------------
# 0.3.1 hardening
# ---------------------------------------------------------------------------------------
echo "Hooks: core.hooksPath from global git config"
shared="$tmp/shared-hooks"; mkdir -p "$shared"
gcfg="$tmp/global-gitconfig"
printf '[core]\n\thooksPath = %s\n' "$shared" >"$gcfg"
new_ws "$tmp/ws-shared" "claude"
git init -q -b main "$tmp/unrelated"
out="$(GIT_CONFIG_GLOBAL="$gcfg" "$kit/bin/install.sh" --apply 2>&1)"; rc=$?
check "install with a global hooksPath exits 0" test "$rc" -eq 0
check "install warns and skips the hook" contains "skipped hook: backend: core.hooksPath comes from global git config" "$out"
check "warning tells what to do" contains "set a repo-local hooksPath" "$out"
check_not "no symlink lands in the shared hooks dir" bash -c "ls -A '$shared' | grep -q ."
check "unrelated repo commit is not affected" env GIT_CONFIG_GLOBAL="$gcfg" git -C "$tmp/unrelated" commit -q --allow-empty -m 'Bad subject.'
check "autoSetupMerge is still set" test "$(git -C "$tmp/ws-shared/backend" config --local branch.autoSetupMerge)" = false
out="$(GIT_CONFIG_GLOBAL="$gcfg" "$kit/bin/doctor.sh" 2>&1 || true)"
check "doctor explains the missing hook" contains "core.hooksPath comes from global git config" "$out"
git -C "$tmp/ws-shared/backend" config core.hooksPath "$tmp/ws-shared/backend/.git/hooks"
GIT_CONFIG_GLOBAL="$gcfg" "$kit/bin/install.sh" --apply >/dev/null 2>&1
check "a repo-local hooksPath installs the hook again" test -L "$tmp/ws-shared/backend/.git/hooks/commit-msg"
check_not "still nothing in the shared dir" bash -c "ls -A '$shared' | grep -q ."

echo "Hooks: moved workspace (dangling link)"
new_ws "$tmp/ws-move" "claude"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
ln -sfn "/old/place/agent-docs/hooks/commit-msg" "$tmp/ws-move/backend/.git/hooks/commit-msg"
out="$("$kit/bin/doctor.sh" 2>&1 || true)"
check "doctor names the dangling hook link" contains "backend commit-msg hook is a dangling link" "$out"
check "doctor says to rerun install-hooks" contains "Rerun agent-docs/hooks/install-hooks.sh" "$out"
out="$("$tmp/ws-move/agent-docs/hooks/install-hooks.sh" 2>&1)"
check "install-hooks relinks a stale link" contains "relinked stale workspace commit-msg hook in backend" "$out"
check "relinked hook resolves" test -x "$tmp/ws-move/backend/.git/hooks/commit-msg"
check_not "stale link is not kept as a previous hook" test -e "$tmp/ws-move/backend/.git/hooks/commit-msg.before-workflow"

echo "install.sh --user-settings with a bad settings.json"
new_ws "$tmp/ws-set" "claude"
rm -rf "$HOME/.claude"; mkdir -p "$HOME/.claude"
printf '{\n  // my comment\n  "theme": "dark"\n}\n' >"$HOME/.claude/settings.json"
cp "$HOME/.claude/settings.json" "$tmp/settings.orig"
out="$("$kit/bin/install.sh" --apply --user-settings 2>&1)"; rc=$?
check "JSONC settings: install exits non-zero" test "$rc" -ne 0
check "JSONC settings: clear message" contains "is not a plain JSON object" "$out"
check_not "JSONC settings: no Done." contains "Done." "$out"
check "JSONC settings: file untouched" cmp "$HOME/.claude/settings.json" "$tmp/settings.orig"
check_not "JSONC settings: no stray temp or backup file" bash -c "ls '$HOME/.claude' | grep -qE 'tmp|bak-workflow'"
check_not "JSONC settings: nothing else was installed" test -e "$tmp/ws-set/AGENTS.md"
printf '{"theme":"dark",}\n' >"$HOME/.claude/settings.json"
out="$("$kit/bin/install.sh" --apply --user-settings 2>&1)"; rc=$?
check "trailing comma: install exits non-zero" test "$rc" -ne 0
check_not "trailing comma: no Done." contains "Done." "$out"
check_not "trailing comma: no stray temp file" bash -c "ls '$HOME/.claude' | grep -q tmp"
printf '[1,2]\n' >"$HOME/.claude/settings.json"
check_not "settings that is not an object is rejected" "$kit/bin/install.sh" --apply --user-settings
printf '{"theme":"dark"}\n' >"$HOME/.claude/settings.json"
check "valid settings still work" "$kit/bin/install.sh" --apply --user-settings
check_not "no tmp file left after success" bash -c "ls '$HOME/.claude' | grep -q '\.tmp'"
rm -rf "$HOME/.claude"

echo "workflow.env is parsed, never sourced"
new_ws "$tmp/ws-env" "claude"
cp "$kit/workflow.env" "$tmp/env.good"
env_with() { cp "$tmp/env.good" "$kit/workflow.env"; sed -i '/^TRACKER_NAME=/d' "$kit/workflow.env"; printf '%s\n' "$1" >>"$kit/workflow.env"; }
pwn="$tmp/pwned"
env_with "TRACKER_NAME=\"\$(touch $pwn)\""
check_not "command substitution is rejected" "$kit/bin/render.sh"
env_with "TRACKER_NAME=\"\`touch $pwn\`\""
check_not "backticks are rejected" "$kit/bin/render.sh"
env_with "TRACKER_NAME=\"it's \$(touch $pwn) done\""
check_not "substitution after an apostrophe is rejected" "$kit/bin/render.sh"
env_with "TRACKER_NAME=ok; touch $pwn"
check_not "a second command on the line is rejected" "$kit/bin/render.sh"
env_with "TRACKER_NAME=\"line one
line two\""
check_not "a value over two lines is rejected" "$kit/bin/render.sh"
env_with "touch $pwn"
check_not "a bare command line is rejected" "$kit/bin/render.sh"
# The three bypasses an earlier linter let through (they ran code when the file was sourced).
env_with "TRACKER_NAME=x touch $pwn"
check_not "bypass a) assignment followed by a command is rejected" "$kit/bin/render.sh"
env_with "TRACKER_NAME='\$(touch $pwn)'
WORKSPACE_NAME=\"\${TRACKER_NAME@P}\""
check_not "bypass b) \${VAR@P} prompt expansion is rejected" "$kit/bin/render.sh"
env_with "TRACKER_NAME='a[\$(touch $pwn)]'
WORKSPACE_NAME=\"\${x[TRACKER_NAME]}\""
check_not "bypass c) array-subscript arithmetic is rejected" "$kit/bin/render.sh"
# shellcheck disable=SC2016  # the dollar signs are literal text for the parser to refuse
for bad in 'WORKSPACE_NAME="${HOME:-x}"' 'WORKSPACE_NAME="${HOME/h/x}"' 'WORKSPACE_NAME="$((1+1))"' 'WORKSPACE_NAME="$1"' 'WORKSPACE_NAME="$NOPE_NOT_DEFINED"' 'WORKSPACE_NAME=$HOME' 'WORKSPACE_NAME=~' "WORKSPACE_NAME=\$'x'" 'WORKSPACE_NAME="x" y'; do
  env_with "$bad"
  check_not "rejected: $bad" "$kit/bin/render.sh"
done
for k in PATH IFS BASH_ENV PS4 SHELLOPTS LD_PRELOAD HOME UNKNOWN_KEY; do
  env_with "$k=/tmp/x"
  check_not "key $k is not allowed" "$kit/bin/render.sh"
done
check "none of them ran" bash -c "! test -e '$pwn'"
env_with "TRACKER_NAME=\"\$(touch $pwn)\""
out="$("$kit/bin/install.sh" --apply 2>&1)" || true
check "install refuses too, with a pointer to SECURITY.md" contains "refusing to load" "$out"
check "install refused before writing anything" bash -c "! test -e '$tmp/ws-env/AGENTS.md'"
env_with "TRACKER_NAME='it'\\''s \$(touch $pwn) literal'"
out="$("$kit/bin/render.sh" 2>&1)"; rc=$?
check "single-quoted free text is accepted" test "$rc" -eq 0
check "single-quoted text stays literal" grep -qF "it's \$(touch $pwn) literal" "$kit/build/workspace/AGENTS.md"
check "single-quoted text did not run" bash -c "! test -e '$pwn'"
env_with "TRACKER_NAME='a & b \\ c \\\\ d'"
"$kit/bin/render.sh" >/dev/null 2>&1
check "'&' and backslashes in a single-quoted value render literally" grep -qF 'a & b \ c \\ d' "$kit/build/workspace/AGENTS.md"
# shellcheck disable=SC2016  # $HOME is meant literally: the parser expands it inside double quotes
env_with 'TRACKER_NAME="Tom'"'"'s $HOME board" # trailing comment'
check "apostrophe and \$VAR inside double quotes are accepted" "$kit/bin/render.sh"
check "\$HOME inside double quotes expands" grep -qF "Tom's $HOME board" "$kit/build/workspace/AGENTS.md"
for f in "$src/workflow.env.example" "$src"/examples/workflow.env.*; do
  repos=2
  if [ "${f##*/}" = "workflow.env.single-repo" ]; then repos=1; fi
  check "shipped $(basename "$f") loads" bash -c "source '$src/lib/lib.sh' && wf_parse_env '$f' && test \${#REPOS[@]} -eq $repos"
  check "shipped $(basename "$f"): \$HOME expands in WORKSPACE_ROOT and CACHE_DIR" bash -c "source '$src/lib/lib.sh' && wf_parse_env '$f' && test \"\$WORKSPACE_ROOT\" = \"\$HOME/development/my-product\" && test \"\$CACHE_DIR\" = \"\$HOME/.cache\""
done
check "a key defined earlier can be used in double quotes" bash -c "printf 'WORKSPACE_NAME=\"Acme\"\nTRACKER_NAME=\"\${WORKSPACE_NAME} board\"\n' >'$tmp/ref.env' && source '$src/lib/lib.sh' && wf_parse_env '$tmp/ref.env' && test \"\$TRACKER_NAME\" = 'Acme board'"
check "REPOS may span lines and carry comments" bash -c "printf 'REPOS=(\n  \"a|a|g/a\" # first\n  \"b|b|g/b\"\n)\n' >'$tmp/arr.env' && source '$src/lib/lib.sh' && wf_parse_env '$tmp/arr.env' && test \${#REPOS[@]} -eq 2 && test \"\${REPOS[1]}\" = 'b|b|g/b'"

echo "Missing keys in workflow.env"
for k in WORKSPACE_ROOT DEFAULT_BRANCH TICKET_KEY COMMIT_TYPES FORGE FORGE_HOST WORKSPACE_NAME TRACKER_NAME TRACKER_HOWTO CHANGE_REQUEST VERIFY_SURFACE REVIEW_FOCUS CONTRACT_IDENTIFIERS CACHE_DIR; do
  grep -v "^$k=" "$tmp/env.good" >"$kit/workflow.env"
  out="$("$kit/bin/render.sh" 2>&1)"; rc=$?
  check "missing $k exits 2" test "$rc" -eq 2
  check "missing $k is named, with an example line" contains "missing 1 required key(s): $k" "$out"
  check "missing $k does not surface as an unbound variable" lacks "unbound variable" "$out"
done
grep -v -E "^(COMMIT_TYPES|TICKET_KEY)=" "$tmp/env.good" >"$kit/workflow.env"
out="$("$kit/bin/doctor.sh" 2>&1)"
check "doctor names every missing key at once" contains "missing 2 required key(s): TICKET_KEY COMMIT_TYPES" "$out"
check "the message shows a ready-to-paste line" contains 'COMMIT_TYPES="feat|fix|refactor|test|docs|chore|ci"' "$out"
sed '/^REPOS=(/,/^)/d' "$tmp/env.good" >"$kit/workflow.env"
out="$("$kit/bin/render.sh" 2>&1)"; rc=$?
check "an empty REPOS list is refused" test "$rc" -eq 2
check "an empty REPOS list is explained" contains "REPOS is empty in workflow.env" "$out"
cp "$tmp/env.good" "$kit/workflow.env"

echo "Uninstall: autoSetupMerge and leftovers"
new_ws "$tmp/ws-asm" "claude"
git -C "$tmp/ws-asm/backend" config branch.autoSetupMerge false      # already off before the kit
git -C "$tmp/ws-asm/web" config branch.autoSetupMerge true           # different value before the kit
"$kit/bin/install.sh" --apply >/dev/null 2>&1
check "install set web to false" test "$(git -C "$tmp/ws-asm/web" config branch.autoSetupMerge)" = false
echo "mine" >"$tmp/ws-asm/AGENTS.md"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
out="$("$kit/bin/uninstall.sh" --apply 2>&1)"
check "pre-existing autoSetupMerge=false is left alone" test "$(git -C "$tmp/ws-asm/backend" config branch.autoSetupMerge)" = false
check "uninstall says it kept it" contains "keep    backend branch.autoSetupMerge=false" "$out"
check "a different previous value is restored" test "$(git -C "$tmp/ws-asm/web" config branch.autoSetupMerge)" = true
check_not "kit markers removed from repo config" bash -c "git -C '$tmp/ws-asm/web' config --local --get-regexp '^workflow\.'"
check "uninstall lists leftover .new files" contains "Leftover .new files" "$out"
check "leftover list names AGENTS.md.new" contains "$tmp/ws-asm/AGENTS.md.new" "$out"

echo "Hooks: core.hooksPath inside the working tree"
new_ws "$tmp/ws-intree" "claude"
for r in githooks husky; do git init -q -b main "$tmp/ws-intree/$r"; git -C "$tmp/ws-intree/$r" commit -q --allow-empty -m init; done
sed -i 's#^  "web|web|my-org/web"#  "githooks|githooks|my-org/githooks"\n  "husky|husky|my-org/husky"#' "$kit/workflow.env"
git -C "$tmp/ws-intree/githooks" config core.hooksPath .githooks            # relative, folder missing
mkdir -p "$tmp/ws-intree/husky/.husky/_"
git -C "$tmp/ws-intree/husky" config core.hooksPath .husky/_                # generated folder, not tracked
out="$("$kit/bin/install.sh" --apply 2>&1)"; rc=$?
check "install exits 0 with in-tree hooksPath repos" test "$rc" -eq 0
check_not "no symlink in .githooks" test -e "$tmp/ws-intree/githooks/.githooks/commit-msg"
check_not ".githooks was not even created" test -e "$tmp/ws-intree/githooks/.githooks"
check_not "no symlink in .husky/_" test -L "$tmp/ws-intree/husky/.husky/_/commit-msg"
check "git add -A stages nothing from the kit" bash -c "git -C '$tmp/ws-intree/husky' add -A && test -z \"\$(git -C '$tmp/ws-intree/husky' status --porcelain)\""
check "install says why and what to do" contains "core.hooksPath points into the working tree" "$out"
check "install advises calling the workspace hook" contains "from your own hook" "$out"
check "autoSetupMerge is still set" test "$(git -C "$tmp/ws-intree/githooks" config --local branch.autoSetupMerge)" = false
out="$("$kit/bin/doctor.sh" 2>&1 || true)"
check "doctor warns (does not fail) for in-tree hooksPath" bash -c "grep -q 'warn .*githooks has no workspace hook on purpose: core.hooksPath points into the working tree' <<<'$out'"
check_not "doctor does not report it as FAIL" bash -c "grep -q 'FAIL .*githooks hook' <<<'$out'"
git -C "$tmp/ws-intree/githooks" config core.hooksPath "$tmp/ws-intree/githooks/.git/hooks"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
check "a hooksPath inside .git is still linked" test -L "$tmp/ws-intree/githooks/.git/hooks/commit-msg"
git -C "$tmp/ws-intree/husky" config core.hooksPath "$tmp/outside-hooks"
mkdir -p "$tmp/outside-hooks"
"$kit/bin/install.sh" --apply >/dev/null 2>&1
check "a repo-local hooksPath outside the working tree is still linked" test -L "$tmp/outside-hooks/commit-msg"

echo "mr-status: gh api graphql arguments"
mkdir -p "$tmp/stubbin"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >>"%s/gh.log"\necho "{}"\n' "$tmp" >"$tmp/stubbin/gh"
chmod +x "$tmp/stubbin/gh"
: >"$tmp/gh.log"
PATH="$tmp/stubbin:$PATH" "$kit/scripts/mr-status.sh" my-org/web 7 >/dev/null 2>&1 || true
graphql="$(grep '^api graphql' "$tmp/gh.log" || true)"
check "mr-status calls gh api graphql" test -n "$graphql"
check "owner is passed as a string (-f)" contains " -f owner=" " $graphql"
check "name is passed as a string (-f)" contains " -f name=" " $graphql"
check_not "owner is not type-converted (-F)" contains " -F owner=" " $graphql"
check_not "name is not type-converted (-F)" contains " -F name=" " $graphql"
check "number stays typed (-F n=7)" contains " -F n=7" " $graphql"

echo "worktree-audit: verdicts"
new_ws "$tmp/ws-wt" "claude"
git init -q -b main "$tmp/wt-origin"; git -C "$tmp/wt-origin" commit -q --allow-empty -m init
rm -rf "$tmp/ws-wt/backend"; git clone -q "$tmp/wt-origin" "$tmp/ws-wt/backend"
git -C "$tmp/ws-wt/backend" worktree add -q -b feat/merged ../wt-merged
git -C "$tmp/ws-wt/backend" worktree add -q -b feat/unpushed ../wt-unpushed
git -C "$tmp/ws-wt/wt-unpushed" commit -q --allow-empty -m "unpushed work"
git -C "$tmp/ws-wt/backend" worktree add -q --detach ../wt-detached
git -C "$tmp/ws-wt/wt-detached" commit -q --allow-empty -m "detached unpushed"
out="$("$kit/scripts/worktree-audit.sh" 2>&1)"
check "merged worktree is SAFE when the base exists" bash -c "grep -q '^SAFE .*wt-merged' <<<'$out'"
check "worktree with an unpushed commit is KEEP" bash -c "grep -q '^KEEP .*wt-unpushed' <<<'$out'"
check "detached worktree with an unpushed commit is KEEP" bash -c "grep -q '^KEEP .*wt-detached' <<<'$out'"
git -C "$tmp/ws-wt/backend" update-ref -d refs/remotes/origin/main
out="$("$kit/scripts/worktree-audit.sh" 2>&1)"
check_not "nothing is SAFE when origin/main is missing" bash -c "grep -q '^SAFE' <<<'$out'"
check "every non-main worktree is UNKNOWN without the base" test "$(grep -c '^UNKNOWN .*wt-' <<<"$out")" -eq 3
check "the missing base is named, with advice" contains "UNKNOWN: backend has no origin/main (fetch, or check DEFAULT_BRANCH" "$out"
check "main checkout is still MAIN" bash -c "grep -q '^MAIN .*backend' <<<'$out'"
git -C "$tmp/ws-wt/backend" fetch -q origin
out="$("$kit/scripts/worktree-audit.sh" 2>&1)"
check "after a fetch the verdicts come back" bash -c "grep -q '^SAFE .*wt-merged' <<<'$out' && grep -q '^KEEP .*wt-detached' <<<'$out'"

echo
echo "passed: $pass, failed: $fail"
(( fail == 0 ))
