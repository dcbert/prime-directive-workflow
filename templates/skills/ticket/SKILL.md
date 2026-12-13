---
name: ticket
description: Standard flow for working a {{TICKET_KEY}} ticket in the {{WORKSPACE_NAME}} workspace, from tracker pull to {{CHANGE_REQUEST}} and report. Use whenever a chat starts with a ticket code ({{TICKET_KEY}}-n) or asks to fix, build or investigate something that belongs to a ticket.
license: MIT
compatibility: Needs git and bash. Expects the prime-directive-workflow kit to be installed in the workspace (agent-docs/scripts/worktree-audit.sh); gh or glab for agent-docs/scripts/mr-status.sh.
metadata:
  author: dcbert
  version: "1.0"
---

# Ticket playbook

Before any other todo, copy the steps below into the todo list word for word. A step you skip stays in the list as `skip: <reason>`. Pick the variant (Feature, Bug fix or Investigation) at step 3 and add its steps under step 5.

## Steps

1. **Pull context.** The ticket from {{TRACKER_NAME}} ({{TRACKER_HOWTO}}): description, comments, links. Also any ticket page in the docs and the `project_<ticket>_state` memory if one exists.
2. **Restate the goal.** In the first reply, write in your own words: the user's goal, the problem behind it, and the smallest change you expect to meet it. Do not wait for confirmation. If the evidence rules out what the ticket asks for, show the evidence and stop.
3. **Scope repos and pick the variant.** Use the AGENTS.md "Where to edit what" table. Grep every affected repo for the named identifier in one batch.
4. **Branches.** In each touched repo: `git switch -c <type>/{{TICKET_KEY}}-<n> --no-track origin/{{DEFAULT_BRANCH}}`. Ask before creating a worktree.
5. **Do the variant's steps** (below).
6. **Verify on the real surface** ({{VERIFY_SURFACE}}). "It compiles" or a green unit test is not a pass. Say "inconclusive" when it is.
7. **Full test suite once**, in the background. Compare failing test names with the `{{DEFAULT_BRANCH}}` baseline instead of counting failures.
8. **Independent review.** Give the `reviewer` agent the repo and branch, not your conclusions. Fix or dismiss each finding with a reason.
9. **Commit and {{CHANGE_REQUEST}} only when the user asks.** Title `type({{TICKET_KEY}}-n): lowercase subject` (the commit-msg hook enforces it). The {{CHANGE_REQUEST}} description opens with the goal from step 2. Then follow the `mr-babysit` skill.
10. **Report.** Open with the goal. Then what changed per repo, how it was verified (paste the evidence), open decisions, {{CHANGE_REQUEST}} links, and an approximate token figure if the session shows one.

## Variants

**Feature.** Name the data shape first and pick its structure (table, typed model, state machine) before writing logic. List what must happen first, what can run in parallel across repos, and which files are shared. Delegate a single-repo change to `implementer` with files, data shape, behaviour and test command.

**Bug fix.** Reproduce it yourself on the same surface first. Write down the candidate causes and rule them out with runtime evidence (logs, DB queries, traces), not by reading code. Fix at the first place the system goes wrong. A guard is a fix only when the state it handles is legitimate. When a cheap test exists, write the failing test before the fix. Data captured from the real system for a test is scrubbed of private identifiers before it is staged. Verify that the original repro now passes and paste before/after output.

**Investigation.** Read-only. The output is a cited answer (file:line, query results) or a recommendation with a tradeoffs table. No branch, no {{CHANGE_REQUEST}}. Push back if the premise is wrong.

## Rules that apply throughout

- **Experiment before asking.** If running something can settle a question (behaviour, output, timing, data), run it. Ask the user only about product or preference calls no experiment can settle.
- **Label every claim** as measured, inferred or guess. Any timing, count, coverage or parity figure goes through the `explain-the-number` skill first.
- **Before asking for a new worktree**, run `agent-docs/scripts/worktree-audit.sh` and offer to reuse or prune a SAFE one (`worktree-cleanup` skill).
- **Replacing code with data or a new implementation:** derive the old-behaviour oracle mechanically from `git show origin/{{DEFAULT_BRANCH}}:<file>` or keep the old code as the oracle. An oracle written from your own reading repeats your misreading.
- **Resume state.** On a multi-step ticket, create `project_<ticket>_state.md` in memory once the plan is clear and update it at each milestone. Contents: branches and worktrees, done, verified, missing, decisions, exact resume commands. Keep its MEMORY.md line to one line. Once the branches are merged and the checkouts are clean, move the file to `memory/archive/` and drop the line.
- **Second time you write the same instruction**, propose turning it into a hook, script or setting instead of more prose.
