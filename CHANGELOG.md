# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- **`pre-commit` hook** that blocks a commit whose added lines hold a Bitcoin address (bech32 or legacy) or a MAC address. These leak in when data captured from real devices, pools or logs becomes a test fixture. Placeholders with `example` in them and repeated-digit MACs pass; known sample values go in a per-repo `.scrub-allow` (one regex per line). Legacy addresses are not checked in lock files or inside long base64 runs. Files git calls binary are scanned as text (a captured reply often ends in a NUL byte), except common binary formats by extension. Installed, chained to an existing hook, checked by `doctor.sh` and removed by `uninstall.sh` like `commit-msg`. Run over 13 real repos (about 390k lines staged as new): the only remaining hits were real addresses (#15).
- **Upgrading an existing workspace:** `install.sh --apply` writes `agent-docs/hooks/install-hooks.sh.new` next to your copy. Merge it (or delete the old file and rerun `install.sh --apply`), then run `agent-docs/hooks/install-hooks.sh` to link `pre-commit`. `doctor.sh` says so until it is linked.
- Memory seed `feedback_scrub_captured_fixtures.md`, an `AGENTS.md` rule and a line in the `ticket` skill's bug-fix variant: scrub captured data before it becomes a fixture (#15).

### Changed
- `doctor.sh` and `uninstall.sh` name the hook in their messages (`backend commit-msg hook is a dangling link`, `relinked stale workspace commit-msg hook in backend`).
### Fixed
- The `reviewer` agent read its change with `git diff origin/<default>...HEAD`, which is empty when the review runs before the commit (the `ticket` skill reviews at step 8 and commits at step 9), and never shows new files. It now uses `git diff origin/<default>` plus `git status --short`, and reads untracked files in full (#14).

## [0.4.0] - 2026-12-10

### Added
- **New agent target `hermes` (Hermes Agent by Nous Research).** `AGENT_TARGETS` accepts `claude`, `codex`, `opencode`, `grok` and `hermes`. The target installs the shared `AGENTS.md` (not duplicated) and the four skills into `.hermes/skills/`. Hermes has no per-agent definition files (subagents are its `delegate_task` tool), so `implementer`, `repo-scout` and `reviewer` are rendered as skills that tell the main agent how to call `delegate_task` and carry the role brief to pass as `context`. `install.sh` prints the one `skills.external_dirs` line (or `hermes skills trust`) the user adds; the kit never edits `~/.hermes`, and `--user-settings` stays Claude-only. `doctor.sh` checks the Hermes CLI and the skills folder (warnings only) and explains when Hermes would refuse `AGENTS.md`. `uninstall.sh` removes the Hermes files like any other target. A claude-only render is unchanged. Hermes refuses an `AGENTS.md` that still has an `AGENT:FILL` comment with a word such as `system` in it (its prompt-injection scan), so the blocks must be filled before the first Hermes session. Documented in `docs/agents.md`, including the limits: no per-role tool restriction or model, children share the working directory, Hermes keeps its own memory in `~/.hermes/memories/`. Checked against Hermes Agent v0.23.6 with its offline commands (`hermes skills list`, `hermes prompt-size`, `hermes skills trust`), not with a model run.
- `tests/agents-load.sh` runs the Hermes checks; CI installs Hermes at a pinned commit after checking the installer's sha256.
- The four skills carry the optional Agent Skills fields `license: MIT`, `compatibility` (at most 500 characters, names the tools and the `agent-docs/` dependency) and `metadata` (string values: `author`, `version`). The Codex, opencode and Grok converters keep them, quoted. `tests/e2e.sh` validates every rendered skill for every target with the reference validator (`skills-ref`, skipped when it is not installed; CI installs a pinned version and requires it).
- README: the hook in action (`Add thing.` rejected with its real error, `feat(GH-12): add thing` accepted) as a short code block on the first screen.
- README: a one-line status under the try-it, and a row in "Compared to" for rule-sync tools (ruler, rulesync, ai-rulez).

### Changed
- README first screen: the pitch line, the hook example, a three-line try-it and the status come before everything else. The release badge is gone (it showed the last tag, not this version) and the Star Trek line moved to the end.
- `assets/social-preview.png` now names Hermes Agent. GitHub has no API for this: upload it by hand in Settings > Social preview.
- Hermes is listed next to the other agents in `docs/README.md`, `docs/customizing.md` and the "Compared to" table, which still said four agents.

### Security
- `workflow.env` is no longer sourced, so the linter bypasses are gone. `wf_lint_env` (a deny-list in front of `source`) is replaced by `wf_parse_env`, a parser that never evaluates the file. It accepts only blank lines, comments, `[export ]KEY=value` and the `REPOS=( ... )` array. The three bypasses from the review now die at the parser, with no code run: the `A=x cmd` prefix assignment, `P='$(...)'` followed by `B="${P@P}"`, and `P='a[$(...)]'` followed by `B="${x[P]}"`. Single quotes are literal (`'\''` is supported); in double quotes only `$NAME` and `${NAME}` expand, from the environment or from an earlier key, and any other `$`, a backtick or an unquoted metacharacter is refused. Values are assigned with `printf -v` and `REPOS` is built as a real array.
- **Behaviour change:** only known keys are accepted (`AGENT_TARGETS`, `WORKSPACE_NAME`, `WORKSPACE_ROOT`, `DEFAULT_BRANCH`, `TICKET_KEY`, `COMMIT_TYPES`, `TRACKER_NAME`, `TRACKER_HOWTO`, `FORGE`, `FORGE_HOST`, `CHANGE_REQUEST`, `VERIFY_SURFACE`, `REVIEW_FOCUS`, `CONTRACT_IDENTIFIERS`, `CACHE_DIR`, `REPOS`). A file that sets `PATH`, `IFS`, `BASH_ENV`, `PS4`, `SHELLOPTS`, `LD_PRELOAD` or any other name is refused with "refusing to load". Add the key to `WF_ENV_SCALARS` in `lib/lib.sh` if you really need a new one.
- SECURITY.md, the README "Safety" section, `docs/BOOTSTRAP.md` and `docs/how-it-works.md` now describe what is enforced. `$NAME` can still copy an environment value (a secret, if you name one) into generated files.

### Fixed
- A missing key in `workflow.env` is now named. Before, `COMMIT_TYPES` missing gave `COMMIT_TYPES must look like feat|fix|docs`, and a missing `WORKSPACE_NAME`, `TRACKER_NAME`, `TRACKER_HOWTO`, `CHANGE_REQUEST`, `VERIFY_SURFACE`, `REVIEW_FOCUS`, `CONTRACT_IDENTIFIERS` or `CACHE_DIR` gave `bin/render.sh: line 58: !v: unbound variable`. Every script now prints one message that lists all missing keys with a ready-to-paste example line for each. An empty `REPOS` list is refused with an example instead of rendering an empty repo map.
- `uninstall.sh` also scans `.hermes` for leftover `.new` files, like it does for the other agent folders.
- `worktree-audit.sh` no longer says SAFE when `origin/<default branch>` is missing. It prints which repo and base are missing ("fetch, or check DEFAULT_BRANCH in workflow.env") and marks every non-main worktree of that repo `UNKNOWN`. A failing `git cherry` is `KEEP`. UNKNOWN is documented in the script header and in the `worktree-cleanup` skill, which also says that squash-merged branches show as KEEP and that this is expected.
- `install-hooks.sh` no longer drops a symlink into the working tree when `core.hooksPath` is a folder inside it (`.githooks`, `.husky/_`): the link had an absolute path and `git add -A` would commit it. It prints advice to call `agent-docs/hooks/commit-msg` from your own hook, and `doctor.sh` warns (does not fail). Hooks folders inside `.git`, and a repo-local `core.hooksPath` outside the working tree, behave as before.
- `scripts/mr-status.sh`: owner and name go to `gh api graphql` with `-f` (always a string), so a repository called `123` is no longer sent as an integer. `n` keeps `-F`.
- `hooks/commit-msg` reads the subject from the first line that is neither blank nor a comment, using `core.commentString` / `core.commentChar` (`auto` counts as `#`). A message that starts with blank lines is accepted when the subject is valid.
- Empty arrays under `set -u` no longer fail on bash 4.0 to 4.3: `${removed_dirs[@]}` in `bin/uninstall.sh`, `${expected[@]}` in `bin/doctor.sh` and the `REPOS` loops in `lib/lib.sh` use `${arr[@]+"${arr[@]}"}`. The minimum bash version stays 4.0 for this reason. Not run on a real bash 4.3 (none on the review box); the 5.2 suite passes.

## [0.3.1] - 2026-12-03

Hardening after an independent review. No change to the file layout.

### Security
- `workflow.env` is linted before it is sourced: command substitution (`$(...)`, backticks), unquoted `;` `|` `&` `<` `>`, bare commands and values that run over a line break are refused by every script. `docs/BOOTSTRAP.md` now tells the agent to single-quote free text, never copy repo text into a value, and show the whole file to the user before `--apply`.
- A `core.hooksPath` that comes from global or system git config and points outside the repo is never written into: the hook is skipped with a warning (it would have run for unrelated repos). `doctor.sh` explains it.
- `--user-settings` validates `settings.json` first and aborts, writing nothing, when it is JSONC or otherwise not a plain JSON object. The merge goes through a temp file that is removed on failure, and "Done." is never printed after a failure.
- CI: actions pinned by full commit SHA, `persist-credentials: false`, a weekly Dependabot job for actions, and the Grok installer is downloaded, checked against a pinned sha256 and then run (it was `curl | bash`).

### Changed
- "Read-only" is reworded to "inspection-only" for `repo-scout` and `reviewer`. They have no edit tools where the agent allows that, but they keep Bash, which can still write. The matrix in `docs/agents.md` and the README now says so per agent (Claude: edit tools denied, Bash can write; Codex: instruction only; opencode: `edit: deny`, bash still allowed; Grok: tool list kept, mapping unverified).
- The `commit-msg` hook accepts unicode letters (`feat(GH-1): éclair`), ignores a trailing `\r` and trailing whitespace (a CRLF message can no longer slip past the trailing-period rule), and only skips its format check for real git-generated subjects (`Merge branch|pull request|...`, `Revert "..."`, `fixup!`, `squash!`, `amend!`) plus the documented `wip:` escape hatch. "Merge the things" is no longer a free pass.
- `uninstall.sh` reverts `branch.autoSetupMerge` only where the kit set it (restoring a previous value if there was one), and lists leftover `*.new` files at the end. Repos installed with 0.3.0 or older keep their `autoSetupMerge=false` on uninstall; unset it by hand if you want it gone. Its header comment about `MEMORY.md` now matches what the code does.
- `install-hooks.sh` replaces a dangling link to a workspace hook after the workspace moved; `doctor.sh` reports such a link and the README says to rerun `install-hooks.sh`.
- The dead Codex hooks link in `docs/agents.md` now points to `https://learn.chatgpt.com/docs/hooks`.
- README: subtitle under the tagline, a release badge, and a plain trademark line.

### Added
- Tests for all of the above (e2e: 62 more checks).
- GitHub Releases for every tag.

## [0.3.0] - 2026-12-03

### Changed
- **Renamed from `agent-workflow` to `prime-directive-workflow`.** Same project, same history up to 0.2.0; the repo is now `dcbert/prime-directive-workflow`. Nothing you installed needs to change: workspace folders (`agent-docs/`, `.claude/`, ...) and `workflow.env` keep their names, so an existing install keeps working. Only URLs and clone commands changed.
- README intro reworked around the new name.
- CI uses `actions/checkout@v7` and `actions/setup-node@v7` (Node 24 runtime), so the Node 20 deprecation warning is gone.

### Added
- Logo (`assets/logo.png`, `assets/logo-512.png`, transparent background so it reads on light and dark GitHub themes) and a 1280x640 social preview (`assets/social-preview.png`).

## [0.2.0] - 2026-12-03

### Added
- `AGENT_TARGETS` in `workflow.env`: any mix of `claude`, `codex`, `opencode`, `grok`. Each agent gets the kit's skills and subagents in its native format and location: `.agents/skills` + `.codex/agents/*.toml` for OpenAI Codex CLI, `.opencode/skills` + `.opencode/agents` for opencode, `.grok/skills` + `.grok/agents` for Grok Build. See `docs/agents.md` for the full matrix and sources.
- Portable memory: for non-Claude agents, the memory seeds go to `agent-docs/memory/` and `AGENTS.md` gets a short section pointing at it.
- `tests/agents-load.sh`: checks with each CLI's own introspection (`grok inspect`, `codex debug prompt-input`, `opencode debug skill/agent`) that the generated files are discovered. A new CI job runs it against pinned Grok Build 1.0.100, Codex CLI 0.173.0 and opencode 1.19.6.
- `bin/render.sh --targets` to render for a given list of agents.

### Changed
- `build/` now holds `rendered/` and `workspace/`. Install, doctor and uninstall work from the `build/workspace/` tree, so a new skill or agent template needs no list update.
- `bin/uninstall.sh` considers every agent target, so it also cleans up after a target you have dropped, and removes the folders it leaves empty and an untouched memory index.
- `bin/doctor.sh` checks the files of every configured target and warns when an agent CLI is missing.
- `--user-settings` is skipped, with a message, when `claude` is not a target.

### Compatibility
- Configs without `AGENT_TARGETS` behave as before (`claude`). A Claude-only render is byte-identical to 0.1.0 for `AGENTS.md`, agents and skills. `lib/lib.sh` changed, so an existing install gets `agent-docs/lib/lib.sh.new` on the next `--apply`: merge it, or delete the old file and re-run.

## [0.1.0] - 2026-12-03

First release.

### Added
- Workspace kit: `AGENTS.md` template, three subagents (`implementer`, `repo-scout`, `reviewer`) and four skills (`ticket`, `mr-babysit`, `explain-the-number`, `worktree-cleanup`).
- `bin/install.sh` (dry run by default, never overwrites, writes `.new` files), `bin/doctor.sh`, `bin/render.sh`, `bin/uninstall.sh`.
- `commit-msg` hook (`type(KEY-n): lowercase subject`, branch prefix match, no co-author trailer) that respects `core.hooksPath` and chains to a hook that was already there.
- `scripts/mr-status.sh` (GitHub or GitLab) and `scripts/worktree-audit.sh`.
- Memory seeds for Claude Code and an opt-in `--user-settings` switch that turns off the co-author trailer, with a timestamped backup.
- Example configs for GitHub and GitLab, `--help` on every entry script.
- End-to-end test (`tests/e2e.sh`) and CI (shellcheck + e2e on Ubuntu).

### Changed
- Layout reorganised into `bin/`, `lib/`, `hooks/`, `scripts/`, `templates/`, `memory-seeds/`, `examples/`, `docs/`, `tests/`. Installed workspaces mirror it under `agent-docs/` (`lib/`, `hooks/`, `scripts/`). A workspace set up with a pre-release layout (`agent-docs/lib.sh`, `agent-docs/git-hooks/`) needs one `bin/install.sh --apply` plus a look at the old files; nothing is deleted for you.
- `workflow.env.example` defaults to GitHub and `PR`; the GitLab version lives in `examples/workflow.env.gitlab`.

[Unreleased]: https://github.com/dcbert/prime-directive-workflow/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/dcbert/prime-directive-workflow/releases/tag/v0.4.0
[0.3.1]: https://github.com/dcbert/prime-directive-workflow/releases/tag/v0.3.1
[0.3.0]: https://github.com/dcbert/prime-directive-workflow/releases/tag/v0.3.0
[0.2.0]: https://github.com/dcbert/prime-directive-workflow/releases/tag/v0.2.0
[0.1.0]: https://github.com/dcbert/prime-directive-workflow/releases/tag/v0.1.0
