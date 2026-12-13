# How it works

```
workflow.env ──► bin/render.sh ──► build/workspace/ ──► bin/install.sh ──► your workspace
 (your values,   {{VAR}} filled,    (one tree with      (dry run first)    + hooks in each repo
  AGENT_TARGETS) converted per      every file at                          + memory seeds
                 agent target       its final path)
```

## The pieces

| Piece | Where | Notes |
|---|---|---|
| Config | `workflow.env` (copy of `workflow.env.example` or `examples/*`) | Plain `KEY="value"` lines plus one `REPOS` array. Parsed by `wf_parse_env` (never sourced, known keys only), see [SECURITY.md](../SECURITY.md) |
| Templates | `templates/` | `AGENTS.md`, subagents, skills. `{{VAR}}` is replaced by `render.sh`; `<!-- AGENT:FILL name ... -->` blocks are left for the agent to write after reading your repos |
| Render | `bin/render.sh` | Writes `build/rendered/` (templates filled in) and `build/workspace/` (every file to install, converted for each agent in `AGENT_TARGETS`, see [agents.md](agents.md)). Fails on any `{{VAR}}` left unresolved. Safe with `&` in values |
| Install | `bin/install.sh` | Dry run by default. Places every file of `build/workspace/`. A target that exists and differs gets a `<file>.new` next to it |
| Doctor | `bin/doctor.sh` | Read-only. Checks tools, files, unfilled placeholders, pending `.new` files, hooks, `autoSetupMerge`, memory |
| Uninstall | `bin/uninstall.sh` | Dry run by default. Looks at every agent target, not only the configured ones. Removes only files that are still identical to what the kit installs, then the folders that leaves empty |
| Hook | `hooks/commit-msg` | Enforces `type(KEY-n): subject`. Chains to a hook that was there before |
| Scripts | `scripts/` | `mr-status.sh` (GitHub or GitLab), `worktree-audit.sh` |
| Memory seeds | `memory-seeds/` | Copied to Claude Code's per-project memory folder and, for any other agent, to `agent-docs/memory/`; only files that do not exist yet |

## What the installer writes

In your workspace (`WORKSPACE_ROOT`):

```
AGENTS.md                                        all targets
agent-docs/       workflow.env  lib/lib.sh  hooks/  scripts/   all targets
agent-docs/memory/                               codex, opencode, grok, hermes
CLAUDE.md (@AGENTS.md)  .claude/agents/  .claude/skills/       claude
.codex/agents/*.toml    .agents/skills/                        codex
.opencode/agents/       .opencode/skills/                      opencode
.grok/agents/           .grok/skills/                          grok
.hermes/skills/  (skills and the three roles as skills)       hermes
```

In each repo listed in `REPOS`: symlinks `commit-msg` and `pre-commit` in the hooks directory git uses (`core.hooksPath` is respected) and `branch.autoSetupMerge=false`.

If `core.hooksPath` points into the working tree (`.githooks`, `.husky/_`), nothing is linked there: a symlink with an absolute path inside the checkout would show up as an untracked file and `git add -A` would commit it. The installer prints a warning and you call `agent-docs/hooks/commit-msg` and `agent-docs/hooks/pre-commit` from your own hooks; `doctor.sh` shows the case as a warning, not a failure. A hooks folder inside `.git`, or a repo-local `core.hooksPath` outside the working tree, is linked as before.

In `~/.claude/projects/<workspace-slug>/memory/`: the memory seeds. The slug is the workspace path with every non-alphanumeric character turned into `-`. That is how Claude Code names the folder today; it is observed behaviour, not a documented interface, so it may change. `doctor.sh` warns when the folder is missing.

With `--user-settings` only: `~/.claude/settings.json` gets `attribution.commit` and `attribution.pr` set to empty strings (no co-author trailer), after a timestamped backup.

## Shared hooks directories (`core.hooksPath` from global or system config)

`install-hooks.sh` follows a `core.hooksPath` that is set in the repo's own config. If it comes from your **global or system** git config and resolves outside the repo, the directory belongs to every repo on the machine, and linking the hook there would run it on unrelated repos. In that case the installer links nothing, prints `skipped hook: ... core.hooksPath comes from global git config ...` and tells you to either set a repo-local `core.hooksPath` (`git -C <repo> config core.hooksPath <dir>`, then rerun `install-hooks.sh`) or call `agent-docs/hooks/commit-msg` from the hook you already have. `branch.autoSetupMerge=false` is still set. `doctor.sh` shows this as a warning, not a failure.

## Moving the workspace

The hooks are symlinks to `agent-docs/hooks/commit-msg`. After you move or re-create the workspace they dangle (git then silently skips the hook). `doctor.sh` reports `hook is a dangling link`. Rerun `agent-docs/hooks/install-hooks.sh` from the new location: it replaces a stale link to a missing workspace hook and leaves anything else alone.

## Which subjects skip the hook's format check

Only subjects that git or a rebase generates: `Merge branch|pull request|remote-tracking branch|tag|commit|changes ...`, `Revert "..."`, `fixup! ...`, `squash! ...`, `amend! ...`, and `wip: ...` as a deliberate escape hatch. The Co-Authored-By rule and a chained previous hook still apply. Trailing whitespace and CRLF line endings are ignored before the checks run. The subject text must start with a lowercase letter or a digit; unicode letters count (case needs a UTF-8 locale on the machine, otherwise any non-ASCII first letter is accepted).

## What the pre-commit hook blocks

Only the lines this commit adds, read as text (a file git calls binary is read too, since a captured reply often ends in a NUL byte; common binary formats are skipped by extension). It blocks on:

- Bitcoin addresses: bech32 (`bc1...`) and legacy (`1...`, `3...`, mixed letters and digits);
- MAC addresses with separators (`aa:bb:cc:dd:ee:ff`, `aa-bb-...`).

These leak in when replies captured from real devices, pools or logs become test fixtures. The hook prints `file:line: kind: value` for each match.

Always allowed: a value containing `example`, a MAC whose every octet repeats one digit (`00:11:22:33:44:55`, `AA:BB:CC:DD:EE:FF`). Legacy addresses are not checked in lock files (`package-lock.json`, `yarn.lock`, `Cargo.lock`, `go.sum`, ...) or inside a run of 120+ base64 characters (inline images): hashes there look like one. A MAC stored as 6 raw bytes is not text and is not found.

Known sample values (a donation address, a public test vector) go in `.scrub-allow` at the repo root: one extended regex per line that must match the whole value; a line starting with `#` is a comment. `git commit --no-verify` skips it once, together with `commit-msg`.

## Existing hooks

If a repo already has a `commit-msg` or `pre-commit` hook, `install-hooks.sh` renames it to `<name>.before-workflow` and installs ours. Ours runs first; when it passes, the old one runs with the same arguments and decides the exit code. A `core.hooksPath` that points into the working tree (`.githooks`, `.husky/_`) is not touched either, tracked hook or not: the installer warns and you call `agent-docs/hooks/commit-msg` and `agent-docs/hooks/pre-commit` from your own hooks. A symlink with an absolute path inside the checkout would show up as an untracked file and `git add -A` would commit it. `doctor.sh` shows this case as a warning.

## Requirements

bash >= 4, git, jq. Optional: `gh` (GitHub) or `glab` (GitLab) for `mr-status.sh`. `tests/agents-load.sh` additionally needs `grok`, `codex`, `opencode` and `hermes` to check what each CLI discovers. The scripts use `readlink -f`, which needs GNU coreutils or macOS >= 12.3. CI runs on Ubuntu; macOS is not tested. On Windows, use WSL.
