# Customizing

**Use the kit for one repository:** copy [the single-repo example](../examples/workflow.env.single-repo) to `workflow.env`, then set your workspace path, forge host, and repository entry.

**Change a rule for everyone in the workspace:** edit `templates/AGENTS.md` (or a skill or agent under `templates/`), then run `bin/install.sh --apply`. The installer will not overwrite the installed file; it writes `AGENTS.md.new`. Merge and delete it, or run `bin/uninstall.sh` first if you have not edited the installed copy.

**Change the commit format:** `COMMIT_TYPES` in `workflow.env` changes the allowed types. The shape `type(KEY-n): lowercase subject` lives in `hooks/commit-msg`; edit `validate()` there and add a case to `tests/e2e.sh`.

**Add a skill or subagent:** drop `templates/skills/<name>/SKILL.md` or `templates/agents/<name>.md` in the kit, in Claude Code format (YAML frontmatter with `name`, `description`, and for agents optionally `tools` and `model`). `render.sh` converts it for every agent in `AGENT_TARGETS`, and `install.sh`, `doctor.sh` and `uninstall.sh` pick it up from `build/workspace/` with no list to update. Keep frontmatter values on one line each; the converter reads `key: value` lines.

**Use your own memory seeds:** edit or add files in `memory-seeds/` and one line per file in `memory-seeds/MEMORY.md`. They are written only when a file with that name does not exist yet, so they never clobber memory the agent has written.

**Variables available in templates:** `WORKSPACE_NAME WORKSPACE_ROOT DEFAULT_BRANCH TICKET_KEY COMMIT_TYPES TRACKER_NAME TRACKER_HOWTO FORGE FORGE_HOST CHANGE_REQUEST VERIFY_SURFACE REVIEW_FOCUS CONTRACT_IDENTIFIERS CACHE_DIR REPO_PATHS REPO_ALIASES MEMORY_NOTE` (`MEMORY_NOTE` is empty for a Claude-only setup and points at `agent-docs/memory/` otherwise). Adding a new one means adding it to `workflow.env.example` and to the `vars` list in `bin/render.sh`.

**Choose agents:** set `AGENT_TARGETS` in `workflow.env` (`claude`, `codex`, `opencode`, `grok`, `hermes`, comma-separated, no spaces), then `bin/install.sh --apply`. To drop a target, run `bin/uninstall.sh --apply` first, or after switching: uninstall always looks at every target, and removes only files that still match what the kit generates. What each agent gets, and where, is in [agents.md](agents.md).

**Change how a target is generated:** the conversions live in the `case "$t"` block of `bin/render.sh`. Add a check to `tests/e2e.sh` for the file shape and to `tests/agents-load.sh` for what the CLI discovers.

**Add a target:** add the name to `WF_ALL_TARGETS` in `lib/lib.sh`, add a `case` branch in `bin/render.sh` and a CLI name in `bin/doctor.sh`. Document every path in `docs/agents.md` with a link to the agent's own docs. A path the agent does not document is a guess, so do not ship it.
