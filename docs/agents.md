# Agent compatibility

Set `AGENT_TARGETS` in `workflow.env` to any comma-separated mix of `claude`, `codex`, `opencode`, `grok` and `hermes` (missing = `claude`, the 0.1.0 behaviour). Every target gets the shared parts. Each one also gets the kit's skills and subagents in its own native format and location.

**Shared by every target:** `AGENTS.md` at the workspace root, the `commit-msg` and `pre-commit` git hooks (git runs them, whichever agent made the commit), `agent-docs/scripts/`, `agent-docs/workflow.env`.

Research done on 2026-12-03 from each agent's official docs and repo (sources below). Verified with `tests/agents-load.sh` against **Grok Build 1.0.100, Codex CLI 0.173.0, opencode 1.19.6 and Hermes Agent 0.23.6**: each CLI's own introspection command confirms it discovers the generated instructions, skills and subagents (for Hermes: instructions and skills; it has no subagent files, see below). CI runs this check with those pinned versions. Nothing here was checked by a model actually *using* a skill in a live session, because that needs a login.

## Matrix

| Feature | Claude Code (`claude`) | OpenAI Codex CLI (`codex`) | opencode (`opencode`) | Grok Build (`grok`) | Hermes Agent (`hermes`) |
|---|---|---|---|---|---|
| **Project instructions** | `CLAUDE.md` containing `@AGENTS.md` (kit writes it) | `AGENTS.md`, native [C1] | `AGENTS.md`, native [O1] | `AGENTS.md`, native [G1] | `AGENTS.md`, native: the git root to working-directory chain, or only the working directory outside a git repo [H1]. Priority `.hermes.md` > `AGENTS.override.md` > `AGENTS.md` > `CLAUDE.md`, first match wins |
| **Skills** | `.claude/skills/<name>/SKILL.md` | `.agents/skills/<name>/SKILL.md` [C2] | `.opencode/skills/<name>/SKILL.md` [O3] | `.grok/skills/<name>/SKILL.md` [G1][G2] | `.hermes/skills/<name>/SKILL.md`. Loaded as project skills only from a git checkout trusted with `hermes skills trust`; otherwise through `skills.external_dirs` in `~/.hermes/config.yaml`, which you add yourself [H2] |
| **Subagents** | `.claude/agents/<name>.md` | `.codex/agents/<name>.toml` with `name`, `description`, `developer_instructions` [C3] | `.opencode/agents/<name>.md`, `mode: subagent` [O2] | `.grok/agents/<name>.md`, Claude-style frontmatter [G1][G3] | **None as files.** Subagents are the `delegate_task` tool [H3]. **Degraded:** `implementer`, `repo-scout` and `reviewer` become skills (`.hermes/skills/<role>/`) that tell the main agent how to call `delegate_task` and carry the role brief to pass as `context` |
| **Inspection-only subagents** (`repo-scout`, `reviewer`) | `tools: Read, Grep, Glob, Bash`: edit tools denied, **Bash can still write** | Not enforceable: a custom agent cannot override the parent's sandbox [C3]. **Degraded:** the instructions start with an inspection-only rule. Bash writes are limited only by the parent's sandbox | `permission: edit: deny`: edit tools denied (`edit` and `write` are `false` in `opencode debug agent`), **`bash` is still `true`, so Bash can still write** [O2] | `tools:` list kept as is, Bash included (Grok documents Claude agent compatibility [G1]). That Grok maps the tool names is not verified, and Bash can still write | Not enforceable: a child inherits all of the parent's toolsets and `delegate_task` takes no toolset parameter [H3]. The skill says "inspection only" as an instruction, and says that it is not a sandbox |
| **Model per subagent** | `model: sonnet/haiku/opus` | **Dropped:** Claude aliases are not Codex models; the subagent inherits the parent's model | **Dropped**, same reason | **Dropped**, same reason (Grok would pin an unknown model name [G3]) | **Dropped.** Children use the parent's model unless `delegation.model` is set in `~/.hermes/config.yaml` for all children (not per role) [H3] |
| **Memory** | Seeds go to `~/.claude/projects/<slug>/memory/` (observed folder naming, may drift) | **Fallback:** `agent-docs/memory/` plus a section in `AGENTS.md`. Codex memories are generated state, off by default, not meant to be edited by hand [C5] | **Fallback:** `agent-docs/memory/`. No built-in memory, only plugins [O5] | **Fallback:** `agent-docs/memory/`. Grok memory is experimental, and its folder name includes a hash of the git remote URL [G1]. The workspace root has no remote and the hash is not documented | **Fallback:** `agent-docs/memory/` plus a section in `AGENTS.md`. Hermes keeps its own agent-written memory in `~/.hermes/memories/` (`MEMORY.md`, `USER.md`), frozen into the prompt at session start [H5]; the kit does not write there. Children cannot use the memory tool [H3] |
| **Agent hooks** | Not targeted | Not targeted: `hooks.json` / `[hooks]`, project layer trusted only [C4] | Not targeted: hooks are JS plugins [O5] | Not targeted: `.grok/hooks/`, needs project trust [G1] | Not targeted: `hermes hooks` (shell-script hooks) |
| **Settings / permissions** | Opt-in `--user-settings`: co-author trailer off in `~/.claude/settings.json` | Not touched: `~/.codex/config.toml`, `.codex/config.toml` [C4] | Not touched: `opencode.json(c)`, `~/.config/opencode/` [O4] | Not touched: `~/.grok/config.toml`, `.grok/config.toml` [G1] | Not touched: `~/.hermes/config.yaml`, `~/.hermes/SOUL.md`. The kit never edits them; `--user-settings` is Claude-only |
| **Custom commands** | Skills double as `/name` | Skills via `/skills` or `$name` [C2] | Kit installs none: skills cover it (opencode also has `.opencode/commands/` [O4]) | Skills appear as `/name` [G1] | Every skill is a `/name` slash command [H2] |

"Inspection-only" is a convention, not a sandbox. The scout and the reviewer have no edit tools where an agent lets the kit say so, but they keep Bash for `git diff`, `git grep` and similar, and a shell can write files (`sed -i`, redirects). The instructions tell them not to. If you need a hard guarantee, run the agent in a read-only sandbox or drop `Bash` from the `tools:` line in `templates/agents/*.md` (that works for Claude Code and Grok; opencode gets only `edit: deny` from the kit, so tighten its `permission:` map by hand).

The git `commit-msg` hook also rejects `Co-Authored-By` trailers, so that rule holds for every agent, not only for Claude Code with `--user-settings`.

## Things to know per agent

**Codex.** Launch it in the workspace root. That folder is not a git repo, so Codex reads only the `AGENTS.md` in the current directory and stops there [C1]. Custom agents in `.codex/agents/` load **only when the project is trusted**. Codex asks on first run, or you can set `[projects."<path>"] trust_level = "trusted"` in `~/.codex/config.toml`. This was verified: without trust, the agents do not appear [C4].

**Grok Build.** At startup, project instructions and skills load **only in a trusted folder**: answer the trust prompt, or run with `--trust` [G4]. Agents load either way (observed with `grok inspect`). Grok also reads `.claude/skills`, `.claude/agents` and `CLAUDE.md` [G1]. With both `claude` and `grok` targets, `grok inspect` shows the `.grok/` copy winning for skills and agents, and `CLAUDE.md` (`@AGENTS.md`) adds one harmless line of context.

**opencode.** It also reads `.claude/skills` and `.agents/skills` [O3], so with several targets it sees the same skill in more than one place. `opencode debug skill` lists each name once (observed). The kit uses the `permission:` frontmatter map. The current docs call it the older format but still read it [O2], and opencode 1.19.6 needs it: the newer `permissions:` list was ignored there (observed).

**Hermes Agent.** Written from the official docs and checked against a real **Hermes Agent v0.23.6** with its offline commands (`hermes prompt-size --json`, `hermes skills list`, `hermes skills trust`, `hermes config set`), no model call and no login. What was and was not checked:

- **AGENTS.md.** Launch `hermes` in the workspace root. Hermes scans every project context file for prompt injection and **blocks the whole file** on a hit. One of the kit's own `AGENT:FILL` comments (the `verify-recipes` one, because it contains the word "system") matches the `html_comment_injection` rule, so the installed, unfilled `AGENTS.md` is not loaded (observed: the context part of the system prompt stays at its minimum). Once the blocks are filled in (BOOTSTRAP step 5), it loads (observed). `doctor.sh` fails on unfilled blocks anyway and, with the hermes target, says why this one matters. The kit does not reword the template, so other targets stay byte-identical.
- **Skills.** `.hermes/skills` is a project skill folder only when the project root, the nearest ancestor with a `.git`, holds it and you ran `hermes skills trust` [H2]. The workspace folder usually is not a git repo, so Hermes finds nothing until you add the folder yourself (the kit never edits `~/.hermes`):

  ```yaml
  # ~/.hermes/config.yaml
  skills:
    external_dirs:
      - /path/to/workspace/.hermes/skills
  ```

  Both routes were observed: seven skills listed as `external`, or as `project` after `hermes skills trust`, and untrusted project skills are not loaded. `install.sh` prints these lines and `doctor.sh` warns when it cannot find the folder in `config.yaml` (a path written with `~` or `${VAR}` is not detected).
- **Subagents.** There are no agent files, only the `delegate_task` tool. A child starts with an empty conversation; it gets the workspace `AGENTS.md` chain only when Hermes was started in the workspace [H3]. The role skills therefore tell the main agent what to pass. Not verified: that a model, given the skill, calls `delegate_task` well. That needs a model and a login.
- **Limits you should know.** No per-role tool restriction (children inherit the parent's toolsets), no per-role model, children share the working directory (turn on `delegation.worktree_isolation` if several edit one repo), and children cannot use memory or ask the user [H3]. The kit's three roles ship as skills named `implementer`, `repo-scout` and `reviewer`, which is also how `AGENTS.md` refers to them.
- **Memory.** Hermes writes its own memory to `~/.hermes/memories/`; the kit's seeds stay in `agent-docs/memory/` and `AGENTS.md` points at them, as for Codex.
- `AGENTS.md` wins over a `CLAUDE.md` that `@AGENTS.md`-imports it, so combining `claude` and `hermes` loads the same text once.

**Claude Code.** Unchanged from 0.1.0 except for the optional skill fields: a claude-only render is byte-identical for `AGENTS.md` and agents, and for skills apart from the added `license`, `compatibility` and `metadata` lines.

## Format conversion done by `bin/render.sh`

- Templates are written once, in Claude Code format (`templates/`).
- **Skills, non-Claude targets:** the frontmatter is rewritten with `name` and `description`, the two fields the Agent Skills format requires [C2][O3][G1], plus the optional `license`, `compatibility` and `metadata` (string values) when the template has them. Every value is a double-quoted string, so a value with `:` or `"` still parses. All rendered skills pass the reference validator (`tests/e2e.sh`). The body and any extra files in the skill folder are copied unchanged.
- **Codex agents:** TOML with `name`, `description` and `developer_instructions` (the Markdown body) as escaped strings.
- **opencode agents:** `description`, `mode: subagent`, and `permission: edit: deny` when the Claude `tools:` list has no Edit/Write (bash stays allowed).
- **Grok agents:** `name`, `description`, `tools`. `model` is dropped.
- **Hermes:** skills as above, in `.hermes/skills/`. Each of the three agent templates becomes a skill of the same name: the frontmatter carries the agent's description prefixed with "Delegate to the <name> role with delegate_task.", and the body is a short how-to-call section, the agent body as the role brief, and the limits listed above.

## Sources

- [C1] Codex, AGENTS.md discovery: <https://learn.chatgpt.com/docs/agent-configuration/agents-md>
- [C2] Codex, skills (`.agents/skills`, `~/.agents/skills`): <https://learn.chatgpt.com/docs/build-skills.md>
- [C3] Codex, subagents and custom agent TOML files: <https://learn.chatgpt.com/docs/agent-configuration/subagents>
- [C4] Codex, config layers and trust: <https://learn.chatgpt.com/docs/config-file/config-basic>; hooks: <https://learn.chatgpt.com/docs/hooks>
- [C5] Codex, memories: <https://learn.chatgpt.com/docs/customization/memories>
- [O1] opencode, instructions (AGENTS.md, CLAUDE.md fallback): <https://opencode.ai/docs/instructions>
- [O2] opencode, agents: <https://opencode.ai/docs/agents/>
- [O3] opencode, skills: <https://opencode.ai/docs/skills/>
- [O4] opencode, commands and config: <https://opencode.ai/docs/commands/>, <https://opencode.ai/docs/config/>
- [O5] opencode, plugins (hooks, storage): <https://opencode.ai/docs/build/plugins/server/>
- [G1] Grok Build CLI README (AGENTS.md, Skills, Agent Profiles, Hooks, Memory, Claude Code Compatibility, File Locations): <https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-shell/README.md>
- [G2] Grok Build, skills: <https://docs.x.ai/build/features/skills-plugins-marketplaces>
- [G3] Grok Build, subagents: <https://docs.grok.com/build/features/subagents> and <https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/16-subagents.md>
- [H1] Hermes, context files: <https://hermes-agent.nousresearch.com/docs/user-guide/features/context-files>
- [H2] Hermes, skills (external directories, project-local skills, trust): <https://hermes-agent.nousresearch.com/docs/user-guide/features/skills>
- [H3] Hermes, delegation (`delegate_task`, inherited tools, context): <https://hermes-agent.nousresearch.com/docs/user-guide/features/delegation>
- [H4] Hermes, configuration: <https://hermes-agent.nousresearch.com/docs/user-guide/configuration>
- [H5] Hermes, which file does what: <https://hermes-agent.nousresearch.com/docs/user-guide/which-file-does-what>
- [G4] Grok Build, project rules and folder trust: <https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/12-project-rules.md>
