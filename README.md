<p align="center">
  <img src="assets/logo-512.png" alt="prime-directive-workflow logo: a navy shield with a glowing terminal chevron and a star" width="120">
</p>

<h1 align="center">prime-directive-workflow</h1>

<p align="center"><strong>Your coding agent's prime directive.</strong></p>

<p align="center">A rule you have typed to your agent three times should be a hook, not a prompt.<br>This kit turns yours into files, hooks and scripts for Claude Code, Codex, opencode, Grok Build and Hermes Agent, in multi-repo workspaces.</p>

<p align="center">
  <a href="https://github.com/dcbert/prime-directive-workflow/actions/workflows/ci.yml"><img src="https://github.com/dcbert/prime-directive-workflow/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
</p>

The commit-msg hook in a real run:

```text
$ git commit -m "Add thing."
commit-msg: subject does not match the format
  subject:  Add thing.
  expected: type(GH-<n>): lowercase subject   (type: feat|fix|refactor|test|docs|chore|ci)

$ git commit -m "feat(GH-12): add thing"
[feature/GH-12 9a333e4] feat(GH-12): add thing
```

```bash
git clone https://github.com/dcbert/prime-directive-workflow && cd prime-directive-workflow
cp workflow.env.example workflow.env && $EDITOR workflow.env   # name, workspace path, repos, AGENT_TARGETS
bin/install.sh                                                  # dry run: shows what would change. Add --apply to write
```

Or open your agent in the folder that holds your repos and say: *Read `<path to prime-directive-workflow>/docs/BOOTSTRAP.md` and set up this workspace.* More in [Quick start](#quick-start).

> **Status: v0.4, opinionated, work in progress.** It is my way of working with an agent, extracted and made configurable. CI runs on Ubuntu; macOS is untested and Windows works only through WSL, untested. Hermes Agent support is checked with its offline commands, not with a model run. Ideas and objections are welcome in [issues](https://github.com/dcbert/prime-directive-workflow/issues).

**Your coding agent forgets the rules by Tuesday.** This kit turns them into files, hooks and scripts that stick. Drop it into a multi-repo workspace and the agent opens one branch per ticket, writes commits the hook accepts, checks against the real system, hands review to an independent subagent, and remembers what you taught it.

Pick any mix of agents with one setting; each gets the same rules, skills and subagents in its own native format. Details in [Agent support](#agent-support).

## Why

- **Agents forget instructions.** A rule you typed three times should be a hook, a script or a setting. This kit makes it one.
- **Green tests are not proof.** The workflow pushes the agent to check behaviour on the running API, in a browser, on real data, and to say whether each claim was measured, inferred or guessed.
- **Cross-repo contracts break quietly.** When an endpoint, DTO or flag changes, every consumer gets checked before "done".

It is opinionated. It is my way of working with an agent in a workspace of several repos, extracted and made configurable. If you disagree with a rule, change the template; that is the point.

## What you get

| Installed to | For | What it does |
|---|---|---|
| `AGENTS.md` | all agents | Workspace rules: repo map, where to edit what, git and ticket conventions, testing habits, reply style |
| Subagents | per agent | `implementer` (scoped change in one repo), `repo-scout` (inspection-only cross-repo search), `reviewer` (independent review). In `.claude/agents/`, `.codex/agents/*.toml`, `.opencode/agents/` or `.grok/agents/`. Hermes has no agent files: the three roles become skills that call its `delegate_task` tool |
| Skills | per agent | `ticket` (tracker to merge request), `mr-babysit` (drive a PR/MR to green), `explain-the-number` (checklist before stating a figure), `worktree-cleanup`. In `.claude/skills/`, `.agents/skills/` (Codex), `.opencode/skills/`, `.grok/skills/` or `.hermes/skills/` |
| `agent-docs/` | all agents | `commit-msg` and `pre-commit` hooks, `mr-status.sh` (GitHub or GitLab), `worktree-audit.sh`, and the config the scripts read |
| each repo you list | all agents | Both hooks, symlinked, and `branch.autoSetupMerge=false` so a new branch never tracks `origin/main` by accident |
| Memory seeds | per agent | Twelve feedback memories with the habits behind the workflow, written only if missing. In Claude Code's project memory folder; in `agent-docs/memory/` for the others |
| `CLAUDE.md`, `~/.claude/settings.json` | Claude Code | `CLAUDE.md` imports `AGENTS.md`. Only with `--user-settings`: co-author trailer off, after a timestamped backup |

The installer never overwrites a file that differs. It writes `<file>.new` next to it and lists it.

## Quick start

Requirements: bash 4+, git, jq. Optional: `gh` or `glab` for `mr-status.sh`. See [Requirements](#requirements).

```bash
git clone https://github.com/dcbert/prime-directive-workflow
cd prime-directive-workflow
```

**Let the agent do it.** Open your agent (Claude Code, Codex, opencode, Grok Build, Hermes Agent) in the folder that holds your repos and say:

> Read `<path to prime-directive-workflow>/docs/BOOTSTRAP.md` and set up this workspace.

It reads your repos, asks at most four questions, writes `workflow.env`, installs, fills in the repo map, and runs `bin/doctor.sh`.

**Or by hand.**

```bash
cp workflow.env.example workflow.env   # GitHub flavour. GitLab: examples/workflow.env.gitlab
$EDITOR workflow.env                   # name, workspace path, repos, ticket key, AGENT_TARGETS
bin/install.sh                         # dry run: shows exactly what would change
bin/install.sh --apply                 # writes files, links hooks, seeds memory
bin/doctor.sh                          # tells you what is still unfilled
```

If your workspace has one repository, start from [examples/workflow.env.single-repo](examples/workflow.env.single-repo) instead.

Then let the agent fill the `<!-- AGENT:FILL ... -->` blocks (repo map, where-to-edit, verify recipes). `doctor.sh` stays red until they are gone.

Changed your mind? `bin/uninstall.sh` (dry run) then `bin/uninstall.sh --apply`. It only removes files you have not edited.

## Example

```text
$ git switch -c feature/GH-12 --no-track origin/main
$ git commit -m "Add thing."
commit-msg: subject does not match the format
  subject:  Add thing.
  expected: type(GH-<n>): lowercase subject   (type: feat|fix|refactor|test|docs|chore|ci)

$ git commit -m "feat(GH-12): add thing"
[feature/GH-12 3f2a1c9] feat(GH-12): add thing

$ agent-docs/scripts/mr-status.sh mine          # sample output, hash and numbers made up
backend #41  CLEAN  feat(GH-12): add thing
```

## Agent support

```bash
AGENT_TARGETS="claude,codex,opencode,grok,hermes"   # in workflow.env; any subset, default claude
```

| | Claude Code | Codex CLI | opencode | Grok Build | Hermes Agent |
|---|---|---|---|---|---|
| `AGENTS.md` rules | ✅ via `CLAUDE.md` | ✅ native | ✅ native | ✅ native | ✅ native (blocked while an `AGENT:FILL` comment is left in) |
| Skills | ✅ `.claude/skills` | ✅ `.agents/skills` | ✅ `.opencode/skills` | ✅ `.grok/skills` | ⚠️ `.hermes/skills`, only for a trusted git checkout or after one line in `~/.hermes/config.yaml` |
| Subagents | ✅ `.claude/agents` | ✅ `.codex/agents/*.toml` (trusted project only) | ✅ `.opencode/agents` | ✅ `.grok/agents` | ⚠️ no agent files: roles are skills that call `delegate_task` |
| Scout/reviewer without edit tools | ✅ no Edit/Write in `tools:`. Bash can still write | ⚠️ instruction only: Codex cannot restrict a custom agent | ✅ `edit: deny`. Bash can still write | ⚠️ `tools:` list kept (with Bash), mapping unverified | ⚠️ instruction only: children inherit all tools |
| Per-agent model | ✅ | ➖ inherits parent | ➖ inherits parent | ➖ inherits parent | ➖ inherits parent |
| Memory seeds | ✅ native memory folder | ⚠️ `agent-docs/memory/` + pointer in `AGENTS.md` | ⚠️ same | ⚠️ same | ⚠️ same |
| Commit-msg and pre-commit hooks | ✅ | ✅ | ✅ | ✅ | ✅ |
| Verified in the real CLI | not in CI | ✅ 0.173.0 | ✅ 1.19.6 | ✅ 1.0.100 | ✅ 0.23.6 (instructions and skills; not a model run) |

✅ native, ⚠️ degraded with a fallback, ➖ dropped on purpose. "Verified" means `tests/agents-load.sh` runs the CLI's own introspection (`codex debug prompt-input`, `opencode debug skill/agent`, `grok inspect`, `hermes skills list` and `hermes prompt-size`) and finds every generated file. No model run, no login. Start the agent from the workspace root. Grok and Codex also want the folder trusted; Hermes wants the skills folder trusted or listed in its config (the kit never edits `~/.hermes`). The full matrix, with doc links, is in [docs/agents.md](docs/agents.md).

The skills are [agentskills.io](https://agentskills.io)-valid (`name`, `description`, `license`, `compatibility`, `metadata`; checked with the reference validator `skills-ref` in CI). They call `agent-docs/scripts/…`, so they work once the kit is installed in the workspace. Copied on their own into another project they still load, but the script steps need the kit.

## How it works

```mermaid
flowchart LR
    env["workflow.env<br/>your values"] --> render["bin/render.sh"]
    tpl["templates/<br/>AGENTS.md, agents, skills"] --> render
    render --> build["build/workspace/<br/>one tree per AGENT_TARGETS<br/>(git-ignored)"]
    build --> install["bin/install.sh<br/>dry run first"]
    seeds["memory-seeds/"] --> install
    hooks["hooks/ + scripts/ + lib/"] --> install
    install --> ws["workspace<br/>AGENTS.md, agent-docs/,<br/>.claude/ .codex/ .agents/ .opencode/ .grok/ .hermes/"]
    install --> repos["each repo<br/>commit-msg + pre-commit hooks"]
    install --> mem["memory seeds<br/>Claude memory folder or agent-docs/memory"]
    ws --> agent(("agent"))
    mem --> agent
    agent -. "AGENT:FILL blocks" .-> ws
    ws --> doctor["bin/doctor.sh"]
```

Everything specific to your project lives in `workflow.env`, plus a few sections the agent writes itself after reading your repos. More in [docs/how-it-works.md](docs/how-it-works.md).

## Principles

1. **Evidence over confidence.** Every claim is measured (with the command), inferred, or a guess. Numbers go through `explain-the-number`.
2. **Verify on the real surface.** A running API, a browser, real data. Compiling and unit tests are not proof of behaviour.
3. **Cross-repo by default** when a contract changes.
4. **Rules become guardrails.** An instruction written twice becomes a hook, a script or a setting.
5. **Memory is maintained.** One state file per long ticket, updated at each milestone, archived after merge.
6. **The human owns irreversible steps.** No merge, push, worktree or data deletion without asking.

## Compared to

| | What you get | Where this kit goes further |
|---|---|---|
| A single `AGENTS.md` / `CLAUDE.md` | One file of prose the agent may or may not follow | Adds a hook that rejects bad commits, scripts, subagents, skills and seeded memory, plus an installer and a doctor |
| `.cursorrules` and editor rules | Per-editor rules, usually per repo | Workspace-wide, many repos, one config; not tied to an editor |
| Hand-rolled `.claude/` / `.codex/` / `.opencode/` / `.grok/` / `.hermes/` folders | Works for one agent, until you set up the next workspace or switch agents | One set of templates rendered for five agents, one `workflow.env`, dry-run install, `doctor`, `uninstall`, tests in CI |
| Rule-sync tools ([ruler](https://github.com/intellectronica/ruler), [rulesync](https://github.com/dyoshikawa/rulesync), [ai-rulez](https://github.com/Goldziher/ai-rulez)) | Keep one set of rule files in step across many agents' formats | Complementary: they sync documents, this adds enforcement (commit hook, scripts, doctor) and multi-repo wiring. If you only need rule sync, use them |
| General skill libraries | Broad engineering skills | Complementary. This is workspace wiring (branches, tickets, MRs, review), not a skill collection. Install those from their own source |

It is **not** a sandbox, an agent framework or a CI replacement, and it does not ship third-party skills.

## Safety

- Dry run by default. `--apply` is explicit.
- Never overwrites a file that differs: you get `<file>.new`.
- `--user-settings` is opt-in, backs up `settings.json` with a timestamp, and does nothing if already applied.
- An existing `commit-msg` or `pre-commit` hook is kept and chained, not replaced. A hooks folder inside the working tree (`core.hooksPath = .githooks` or `.husky/_`) is left alone too: a link there would show up as an untracked file and could be committed, so call `agent-docs/hooks/commit-msg` and `agent-docs/hooks/pre-commit` from your own hooks there.
- If `core.hooksPath` comes from your **global or system** git config and points outside the repo, the hook is not installed (that directory is shared by every repo on the machine). Set a repo-local `core.hooksPath`, or call `agent-docs/hooks/commit-msg` and `agent-docs/hooks/pre-commit` from your own hooks.
- `workflow.env` is **parsed, never sourced**. Only `KEY=value` lines for known keys, comments and the `REPOS=( ... )` array are accepted. `$(...)`, backticks, `${VAR@P}` and other `${...}` forms, a command after a value, unknown keys such as `PATH` and multi-line values are refused with a line number, so the file cannot run code. Its values still become text in the files your agent reads, so read it anyway.
- The `commit-msg` hook skips its format check only for subjects git generates: `Merge branch|pull request|remote-tracking branch|tag|commit|changes ...`, `Revert "..."`, `fixup!`, `squash!`, `amend!`, and the deliberate escape hatch `wip: ...`. The Co-Authored-By rule still applies to them. Unicode letters are fine in the subject (`feat(GH-1): éclair`).
- The `pre-commit` hook blocks a commit whose added lines hold a Bitcoin address or a MAC address (data captured from devices, pools or logs that becomes a fixture). Obvious placeholders pass (`example` in the value, `00:11:22:33:44:55`); list known sample values in `.scrub-allow` at the repo root, one regex per line matching the whole value. It reads text only and is a net for two kinds of identifier, not a secret scanner.
- **Moved the workspace?** The hook symlinks in your repos still point at the old location. `bin/doctor.sh` reports them as dangling; rerun `agent-docs/hooks/install-hooks.sh` from the new location to relink.
- No tokens: scripts use the login of `gh` or `glab`. Do not put secrets in `workflow.env`.
- Details of what the `workflow.env` parser accepts and refuses: [SECURITY.md](SECURITY.md).
- The templates are instructions to an AI. Read `templates/` and `memory-seeds/` before you install them.

## Requirements

- bash 4 or newer (macOS ships 3.2: `brew install bash`), git, jq
- Optional: `gh` for GitHub or `glab` for GitLab (only `mr-status.sh` needs them)
- GNU-style `readlink -f`: Linux, or macOS 12.3 or newer
- Tested in CI on Ubuntu. macOS is untested; Windows works through WSL, untested
- At least one agent: Claude Code, OpenAI Codex CLI, opencode, Grok Build or Hermes Agent. `doctor.sh` warns if the CLI for a target is not on PATH, and installs the files anyway
- Claude Code memory: the folder name is derived from the workspace path the way Claude Code does it today. That is observed behaviour, not a documented interface, and may drift; `doctor.sh` warns if the folder is not where it expects

See [First-run troubleshooting](docs/troubleshooting.md) if setup stops with an error or skips a file.

## Layout

```
assets/         logo.png  logo-512.png  social-preview.png (1280x640, for Settings -> Social preview)
bin/            install.sh  doctor.sh  render.sh  uninstall.sh
lib/            lib.sh            shared helpers and config validation
hooks/          commit-msg  pre-commit  install-hooks.sh
scripts/        mr-status.sh  worktree-audit.sh
templates/      AGENTS.md  agents/  skills/   ({{VAR}} placeholders + AGENT:FILL blocks)
memory-seeds/   generic feedback memories + MEMORY.md lines
settings/       user-settings fragment
examples/       workflow.env.github  workflow.env.gitlab
docs/           agents.md  how-it-works.md  customizing.md  BOOTSTRAP.md (agent-facing)
tests/          e2e.sh  agents-load.sh (needs the agent CLIs)
```

## Roadmap

- More targets (Cursor, Gemini CLI) once their formats are checked the same way
- Agent-native guardrails (Codex and Grok `PreToolUse` hooks) next to the git hook
- macOS in CI
- `bin/upgrade.sh` that merges `.new` files instead of leaving them to you
- `uninstall.sh` that can also restore `settings.json` from the backup
- More hooks: branch name check, protected-branch push guard

Ideas and objections are welcome in issues. Small starter tasks carry the [good first issue](https://github.com/dcbert/prime-directive-workflow/labels/good%20first%20issue) label, bigger ones [help wanted](https://github.com/dcbert/prime-directive-workflow/labels/help%20wanted). See [CONTRIBUTING.md](CONTRIBUTING.md).

Boldly going to production is fine. Doing it without a ticket, a branch and a review is not.

## License

[MIT](LICENSE) © 2026 Davide Bert

Star Trek is a trademark of CBS Studios Inc. This project is unaffiliated.
