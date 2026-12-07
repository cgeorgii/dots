# Claude Code accounts

Claude Code keeps one login per config directory: the personal account lives in
`~/.claude` and the work account in `~/.claude-work`. The `claude` command picks
between them from the directory it starts in, using
`modules/dev/claude/accounts`, and refuses to start in a directory that file
does not list.

## Assigning a directory

Each line of the accounts file is a directory followed by the config directory
of its account, or `default` for the personal one:

```
~/code/work  ~/.claude-work
~/code       default
```

The longest matching directory wins. The file is read on every start, so an
edit applies to the next `claude` without a rebuild.

A git worktree counts as its main repository, so a worktree of a work project
checked out under `/tmp` still uses the work account.

## Running somewhere unlisted

For a one-off session in a directory that is not listed, name the account:

```sh
CLAUDE_ACCOUNT=default claude
CLAUDE_ACCOUNT=~/.claude-work claude
```

`/status` inside a session shows which account it is logged in to.
