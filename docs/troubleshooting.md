# First-run troubleshooting

## Bash 4 or newer is required

If the kit says `workflow: bash >= 4 is required` on macOS, it found the system Bash (3.2). Run `brew install bash`, make sure the newer Bash is first on your PATH, and check `bash --version` before trying again. See the [requirements](../README.md#requirements).

## Required keys are missing from workflow.env

The message `workflow: workflow.env is missing N required key(s)` lists the keys you need to add or fill in. Copy those lines from [workflow.env.example](../workflow.env.example) and set them for this workspace. Keep the settings you already added. See [how to write the config](BOOTSTRAP.md#3-write-the-config).

## The kit refuses to load workflow.env

Look for the line number in the message above `refusing to load`. The parser accepts comments, `KEY=value` lines for known keys, and the `REPOS=( ... )` array. Remove any unknown keys or shell commands and fix the reported line. Do not source the file to get around the check. See the [parser rules](../SECURITY.md#read-this-before-you-run-anything).

## Doctor reports unfilled files

If `bin/doctor.sh` reports `unfilled: AGENTS.md`, replace each `AGENT:FILL` comment with workspace information or remove it if that section does not apply. Remove the whole comment, including the marker. Check any other files Doctor lists, then rerun it. See [what to put in each block](BOOTSTRAP.md#5-fill-the-agentfill-blocks).

## Hermes skips AGENTS.md or skills

Hermes can block the whole `AGENTS.md` if it sees an unfilled comment that matches its safety check. Fill the remaining blocks. If Hermes still cannot find the skills, trust the workspace if it is a Git checkout you trust (`hermes skills trust /path/to/workspace`), or add the absolute path to `.hermes/skills` under `skills.external_dirs` in your Hermes config. See [Hermes setup and behaviour](agents.md#things-to-know-per-agent).

## The commit hook was skipped

The kit does not link hooks into a shared directory set by global or system `core.hooksPath`. For that case, set a repo-local hooks directory and rerun `agent-docs/hooks/install-hooks.sh`, or call the workspace hooks from your existing hooks. If the path points inside the working tree, such as `.githooks`, keep it and call `agent-docs/hooks/commit-msg` and `agent-docs/hooks/pre-commit` from your own hooks instead. See [how the installer handles shared hook directories](how-it-works.md#shared-hooks-directories-corehookspath-from-global-or-system-config) and the [working-tree hook note](../README.md#safety).

## Installation left a .new file

The installer found a file that differs from the one it would write. It kept the existing file and put the proposed version alongside it as `<file>.new`. Compare them, merge the changes you want into the original, then delete the `.new` copy and rerun Doctor. See [what the installer writes](how-it-works.md#what-the-installer-writes).
