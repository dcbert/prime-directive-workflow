# Security policy

## Read this before you run anything

- **`workflow.env` is parsed, not sourced, so it cannot run code.** Every kit script reads it with a small parser (`wf_parse_env` in `lib/lib.sh`) instead of `source`. It accepts only blank lines, `# comments`, `[export ]KEY=value` for the keys the kit knows (`workflow.env.example` lists them), and the `REPOS=( ... )` array. A value is made of `'single-quoted'` text (literal; write an embedded quote as `'\''`), `"double-quoted"` text in which only `$NAME` and `${NAME}` expand (an environment variable such as `$HOME`, or a key defined earlier in the file), and bare words of letters, digits and `_ . / : @ % + , = -`. Everything else is refused with the line number: `$(...)`, backticks, `${NAME@P}` and the other `${...}` operators, `$1`, a command after a value (`KEY=x touch f`), a second assignment on one line, values that span lines, unquoted `;`, `|`, `&`, `<`, `>` and `~`, and any key not on the allowlist (so `PATH`, `IFS`, `BASH_ENV`, `PS4`, `LD_PRELOAD` cannot be set). One caveat: `$NAME` reads any environment variable, so `"$GITHUB_TOKEN"` would copy that secret into the generated files; never reference anything but paths such as `$HOME`. A value is data: even a literal `$(...)` in single quotes is never executed, only copied into the generated files as text. That makes a `workflow.env` from someone else safe to load, but not safe to trust: its values still end up in files your agent reads as instructions, so read it. The scripts also validate the values they use in regexes, git refs and API paths. Write free-text values in single quotes and never paste text from a repo, ticket or web page into a value as is.
- **The installer writes into your workspace and, with `--user-settings`, into `~/.claude/settings.json`.** It is a dry run unless you pass `--apply`, never overwrites a file that differs (it writes `<file>.new`), and keeps a timestamped backup of `settings.json`. Read the dry-run plan.
- **Git hooks run on every commit** in the repos you list. The `commit-msg` hook only reads the message and your config; the `pre-commit` hook only reads the staged diff and `.scrub-allow`. You should still read both in `hooks/`.
- **The kit never reads or stores tokens.** `mr-status.sh` uses the login of `gh` or `glab`. Do not put credentials in `workflow.env`.
- **Project trust in Codex and Grok Build.** Codex loads `.codex/agents/` and Grok Build loads project instructions and skills only after you trust the folder, and Hermes Agent loads project skills only after `hermes skills trust` (or a `skills.external_dirs` entry). The kit never marks a folder as trusted for you and never edits `~/.hermes/config.yaml`; read the generated files before you do.
- **Templates are instructions for an AI agent.** Review `templates/` and `memory-seeds/` before installing: they change how your agent behaves, including what it may do without asking.

## Reporting a vulnerability

Please do not open a public issue. Use GitHub's private vulnerability reporting: **Security → Report a vulnerability** on <https://github.com/dcbert/prime-directive-workflow>. If that is not available, open an issue that says only that you have a security report, and no details, and I will contact you.

I aim to answer within a week. This is a hobby-scale project, so there is no bounty and no SLA, but I will credit you if you want.

## Supported versions

Only the latest release.
