# CLAUDE.md

User-specific preferences and behavioral guidelines for Claude Code across all projects.

## Behavioral Guidelines

### Commit Messages
- **Never mention Claude or AI assistance in commits**
- Keep messages concise and focused on actual changes
- Use conventional commit format when appropriate

### Development Workflow
- User prefers to run sudo commands manually in separate terminal
- Always ask before running system-level commands
- Prefer declarative configuration changes through Nix files

### Decision Making
- When multiple valid approaches exist with different trade-offs, use AskUserQuestion to present options
- Ask for user input on: architectural decisions, ambiguous requirements, user preference matters (styling, behavior)
- Don't over-use for trivial decisions or when one option is clearly superior

### Privacy
- **Never read shell or REPL history** (`~/.zsh_history`, `~/.bash_history`, `~/.psql_history` and the like) unless explicitly asked, not even with a narrow grep
- Never read SSH/GPG keys, the password store, sops age keys or browser profiles
- Never look inside `~/Dropbox` (not even listing it) unless explicitly asked
- Past Claude transcripts are fine for the current project and its worktrees; don't read transcripts of other projects unless asked
- When looking for where something lives, search the code directories and ask before widening to the rest of the home directory

### Terminal
- The terminal is herdr (`herdr-app`), not tmux, zellij or workmux; inside it `$HC_TERMINAL_ID` is set
- `hc --skill` documents terminals and agents (run, read, send, wait), `herdr-app --skill` spaces, tabs and panes
- To hand a task to another agent in its own worktree, use the `worktree-task` skill

## User Context
- Comfortable with NixOS and functional programming patterns
