---
name: worktree-task
description: Start a task in a new git worktree as its own herdr space, with a Claude Code agent already working on it, and follow it from here. Use when the user asks to start, hand off or parallelise work "in a new worktree", "in a separate branch/space", or to spin up another agent on a task.
user-invocable: true
---

# Start a task in a new worktree (herdr)

Each task gets a git worktree and a herdr space opened in it, running `claude`
with the task as its first message. herdr nests worktree spaces under their
repo's space in the sidebar, with branch, ahead/behind and changes.

This needs herdr: `$HC_TERMINAL_ID` is set inside it. If it is not set, say so
and stop. For anything beyond the steps below, run `hc --skill` (terminals,
agents, waiting, messages) or `herdr-app --skill` (spaces and the window).

## 1. Agree on the task

From the request, settle with the user, briefly:
- **Branch**: short kebab-case (`fix-niri-monitors`); it must not exist yet.
- **Base**: the current `HEAD` unless they name another ref. Uncommitted
  changes here do not travel to the worktree; mention it if there are any.
- **Task**: a self-contained brief. The new agent sees nothing of this
  conversation, so include the goal, relevant files, constraints and what
  "done" means.

## 2. Create the worktree

Checkouts go where herdr's own New worktree dialog puts them, so its Open and
Remove worktree entries work on them too:

```sh
repo=$(basename "$(git rev-parse --show-toplevel)")
dir="$HOME/.herdr/worktrees/$repo/${branch//\//-}"
git worktree add -b "$branch" "$dir" "${base:-HEAD}"
```

If the repo has an `.envrc`, run `direnv allow "$dir"` so the dev shell loads
there (it is the same file this checkout already uses).

## 3. Open it as a herdr space with the agent

End the brief with how to report back, using this terminal's id:

```sh
herdr-app do space.new \
  --folder "$dir" \
  --argv '["claude"]' \
  --task "$brief

When you finish, or are stuck and need a decision, report with:
hc send $HC_TERMINAL_ID '<branch>: <one-line summary>'" \
  --focus false
```

`--focus false` keeps the user where they are. The reply names the new
`terminal` (e.g. `t12`): note it with the branch.

## 4. Follow it

Tell the user the space exists and what it is doing, then carry on. Messages
sent with `hc send` arrive here as new prompts. To check on it:

- `hc get <terminal>`: its status (`working`, `idle`, `done`, `blocked`).
- `hc read --lines 80 <terminal>`: its screen and recent history.
- `hc wait <terminal>`: block until its turn ends (only when the user wants
  to wait for it).
- `hc send <terminal> "<text>"`: answer a question it asked.

Do not merge, rebase or delete the worktree yourself. When the user is done
with it, herdr's space menu has Remove worktree, or
`git worktree remove "$dir"`.
