# {{WORKSPACE_NAME}} — multi-repo workspace

Parent folder: `{{WORKSPACE_ROOT}}` (not a git repo). Each child is its own git repo with its own remote. Treat a change as **cross-repo** whenever APIs, DTOs, auth, deploy or user flows are involved.

Each repo may have its own `AGENTS.md` or `CLAUDE.md`. Read it before changing that repo.

<!-- AGENT:FILL domain-docs — link the product knowledge base or glossary if one exists (path + one line on what it holds). Delete this block if there is none. -->

## Repo map

<!-- AGENT:FILL repo-map — table: Path | Role | Stack | Run | Test. One row per repo: {{REPO_PATHS}} -->

## Where to edit what

<!-- AGENT:FILL where-to-edit — table: Change | Primary repo | Also check. Derive it from how the repos call each other (HTTP clients, shared DTOs, fixtures, generated types). -->

## Agent working rules

1. **Scope the repo first.** Say which repo you are changing. Keep searches scoped to that path.
2. **Cross-repo by default for contracts.** Renames, new fields, auth changes and changed flows: check every consumer (and fixtures) before calling it done.
3. **Use the docs before inventing domain terms.**
4. **Respect multi-git.** Commits are per child repo. Only commit when asked; stage only that repo's files.
5. **Match the existing style** of the target repo. No drive-by refactors across repos.
6. **Deploy and CI** differ per repo. Read the repo's pipeline before changing images or env vars.

## Git and ticket conventions

- **One ticket per chat.** Pull the ticket from {{TRACKER_NAME}} first ({{TRACKER_HOWTO}}). Then create a branch in every repo the ticket touches.
- **Branches:** `<type>/{{TICKET_KEY}}-<n>` (e.g. `feature/{{TICKET_KEY}}-12`, `fix/{{TICKET_KEY}}-13`), created with `git switch -c <branch> --no-track origin/{{DEFAULT_BRANCH}}`. Without `--no-track` the branch tracks `origin/{{DEFAULT_BRANCH}}` and a push can target it.
- **Worktrees:** never create one without asking. Run `agent-docs/scripts/worktree-audit.sh` first.
- **Commit and {{CHANGE_REQUEST}} titles:** `type({{TICKET_KEY}}-<n>): lowercase subject`. `type` is one of `{{COMMIT_TYPES}}` and matches the branch prefix (`feature` → `feat`). No trailing period. Optional one-paragraph body on the why. **No `Co-Authored-By` trailer.** The `commit-msg` hook enforces this.
- **Someone else may switch branches in the same checkout.** Re-check `git branch --show-current` before reporting or committing.

## Code and testing habits

- **Comments:** default to none. Write one only when the *why* is not obvious (hidden constraint, workaround). Never reference the ticket in code comments.
- **Iterate against the running system** ({{VERIFY_SURFACE}}). Run the full test suite once at the end, in the background.
- **Compare test results by name.** Diff the set of failing test names against the `{{DEFAULT_BRANCH}}` baseline; never compare totals.
- **Captured data becomes a fixture only after scrubbing.** Replace wallet addresses, MAC addresses, serials, hostnames and emails in device replies, logs and database rows with placeholders. The `pre-commit` hook blocks wallet and MAC addresses; the rest is on you.
- **Before any command that can drop or recreate data**, print which databases or files it will touch.
- **Long logs and temp files** go under `{{CACHE_DIR}}`, not `/tmp`.

<!-- AGENT:FILL verify-recipes — the exact commands to start the system locally and check one behaviour end to end, per repo. -->

## Reply style

- **Lead with the outcome.** First line: what was found or done, or the decision needed.
- **Short declarative sentences**, one thought each. Tables for comparisons, alternatives and per-repo status.
- **Every claim carries evidence or a label:** measured (command, query, file:line), inferred, or guess. Numbers follow the `explain-the-number` skill.
- **Never hand the user a check you could run.** Run it, or say why you couldn't.
- **No invented links or references.** Link only {{CHANGE_REQUEST}}s, jobs, pages and files seen in this session.
- **Say who is affected** (end user, operations, next maintainer) and what changes for them, before implementation detail.
- **Plain international English.** Readers may be non-native: common words, no idioms.
- **Keep every required section** (open decisions, what is unverified, follow-ups).

## Working speed

- Fire independent calls in one batch: greps across repos, `git status` per repo, doc and memory reads.
- Fan out one inspection-only search agent per repo for cross-repo questions.
- Run long jobs (full test suite, builds, `docker compose up`) in the background.
- No re-read of a file you just edited; no full suite to confirm a one-line change.

## Skills and agents

| Name | Use |
|---|---|
| `ticket` skill | Every ticket: steps copied into the todo list |
| `mr-babysit` skill | {{CHANGE_REQUEST}} status and driving {{CHANGE_REQUEST}}s to green (`agent-docs/scripts/mr-status.sh`) |
| `explain-the-number` skill | Before reporting any measured figure |
| `worktree-cleanup` skill | Before pruning or creating a worktree |
| `implementer` agent | A scoped change in one repo, with its test command |
| `repo-scout` agent | Where an identifier is defined and used across repos |
| `reviewer` agent | Independent review before merge; give it the branch, not your conclusions |

Config the scripts read: `agent-docs/workflow.env`. Git guardrails: `agent-docs/hooks/`; rerun `agent-docs/hooks/install-hooks.sh` after cloning a repo.{{MEMORY_NOTE}}
