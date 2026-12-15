# herdr

herdr is the terminal: a desktop app that holds spaces, tabs and panes, and
tracks the coding agents running in them. Start it as `herdr-app`. Inside it
every shell has `$HC_TERMINAL_ID` set, which scripts and Neovim use to tell
they are running in herdr.

## Keys

The keybindings are in `modules/terminal/herdr/keys.json`, which is linked
into the checkout, so edits apply without a rebuild. They follow the old
tmux and zellij setup:

| Key | Action |
|-----|--------|
| `C-s` then `v` / `n` | Split right / down |
| `C-s` then `x` | Close the pane |
| `C-s` then `c` | New tab |
| `C-s` then `t` | New pane, stacked with the pane (see [Stacks](#stacks)) |
| `C-h/j/k/l` | Move between panes, and on into Neovim windows |
| `C-S-h/j/k/l` | Move the pane into and through stacks (see [Stacks](#stacks)) |
| `M-S-h/j/k/l` | Swap the pane with its neighbour |
| `M-h` / `M-l` | Previous / next tab |
| `M-j` / `M-k` | Next / previous space |
| `M-1`…`M-9` | Go to a space |
| `C-1`…`C-9` | Go to a tab |
| `M-Up` / `M-Down` | Previous / next agent |
| `C-S-z` | Zoom the pane |
| `C-S-n` | New space |
| `C-S-b` / `M-n` | Hide or show the sidebar |
| `M-S-n` | Fold the sidebar to its rail, or unfold it |
| `C-S-p` | Command palette |
| `C-S-Space` | Picker: spaces, tabs and agents |
| `F2` / `S-F2` | Rename the tab / space |
| `C-?` | All keys |

`C-s` opens a small popup listing the keys it takes; any other key closes it.

`C-h/j/k/l` cross between herdr panes and Neovim windows in both directions:
in a pane running Neovim, herdr hands the key to Neovim, which moves between
its own windows and asks herdr to move on at the edge
(`modules/editor/neovim/nvim/lua/herdr.lua`).

## Stacks

A stack is a column of panes of which one is open and the others are folded
down to their headers, as in the zellij setup with meld. A stacked pane's
header shows its place in the stack, such as `2/3`.

- `C-s t` opens a new pane at the bottom of the focused pane's stack, or
  stacks a new pane with a pane on its own, as zellij's stacked new pane did.
  The new pane is the open one.
- `C-h/j/k/l` (or a click) onto a folded pane opens it and folds the one
  that was open.
- `C-S-j` / `C-S-k` move a pane one place down or up through its stack. At
  the end of the stack it breaks out on that side, taking half of the stack's
  height; a stack left with one pane is an ordinary pane again. A pane on its
  own joins the pane or stack below or above it, entering on the side it came
  from, so `C-S-j` into a stack and `C-S-k` straight after put it back.
  Only panes in the same column stack: a pane above or below a row of panes
  stays where it is (a fixed height given to a pane in a row would be its
  width). Splitting the open pane of a stack sideways ends the stack at the
  next stack key, giving its panes their height back.
- `C-S-h` / `C-S-l` take the pane into the column on that side, at the
  bottom of its stack (or stacked with the pane there).

herdr has no stacks of its own, so they are drawn with pane sizes: a folded
pane is given a fixed height of 34 px (its header with a little room) and
the open one the stack's share of the column, so folded panes stay folded
when the window changes size. A pane crosses into another column by
swapping places with an empty placeholder pane (the `meld` mod) split off
where it is to go. Which pane is next to which, and what share each has,
comes from the split tree herdr-core keeps in
`~/.local/state/herdr-core/default/docs.json`, as herdr doesn't tell mods.
The pane headers (`dots-pane`) take the keys and keep the stacks in herdr's
shared state. Focus stays on the pane being moved throughout: herdr focuses
a new pane, so focus is sent back in the same tick as the split.

Some things zellij did aren't there: `M-j`/`M-k` still switch spaces rather
than skip past a stack, and closing the open pane of a stack leaves its space
to whichever neighbour herdr picks until another pane is focused.

## Mods

The prefix popup and the pane navigation are herdr mods, small JavaScript
views under `modules/terminal/herdr/`. Folders in `mods/` are linked into
`~/.config/herdr-app/mods/` and pick up edits at once. The four `nav-<direction>`
mods are built by Nix from `nav.js`, so changes there need a rebuild.

herdr's own layouts and mods are read-only: it restores them on every start.
So the window runs `layouts/dots.json`, a copy of the shipped `main` layout
that uses copies of the shipped mods: `dots-side` (sidebar), `dots-tabs`
(tab bar), `dots-pane` (pane header) and `dots-picker` (`C-S-Space`). They
draw a still hourglass for a working agent in place of the spinner, in a
`working()` helper at the top of each file; `dots-pane` also takes the stack
keys and shows a pane's place in its stack.

The copies don't follow herdr updates. To pick up a new version, clone the
shipped ones again under a spare name, for example
`herdr-app do mod.clone '{"name":"sheet-side","as":"tmp-side"}'` (and
`layout.clone` for `main`), copy them over the ones in the checkout, and
carry the `working()` change, the stack parts of `dots-pane` and the `dots-*`
mod names over.

## Settings, fonts and colours

`settings.json` is linked into the checkout, and the app writes its Settings
window back to it, so changes made in the GUI show up in `git status`.
Commit them to keep them.

The fonts are the exception: herdr names them in `settings.json` rather than
reading fontconfig, so every rebuild sets `font` and `ui_font` back to the
shared monospace font. Change that in the shared style, not in herdr.

The theme follows tinty (see [Themes](themes.md)): a theme switch rewrites
`~/.config/herdr-app/themes/tinty.json`, which the app reloads at once. herdr's
theme can't hold colours 16–23, so the shell prints them from
`~/.config/tinted-theming/herdr-palette` at the next prompt instead; a
terminal sitting in a full-screen program catches up once it is back at the
prompt.

## Agents and worktrees

herdr lists the running agents in the sidebar, and `M-Up`/`M-Down` jump
between them. It nests git worktree spaces under
their repository's space, with the branch and its changes.

To hand a task to a new agent in its own worktree, ask Claude Code to start
it in a new worktree, or run `/worktree-task`: it creates the worktree under
`~/.herdr/worktrees/<repo>/<branch>`, opens a space there running `claude`
with the brief, and the new agent reports back to the terminal that started
it. Remove the worktree from the space's menu when done with it.

Two command-line tools drive herdr from inside it: `hc` for terminals and
agents (`hc get`, `hc read`, `hc send`, `hc wait`) and `herdr-app do` for
spaces and the window. Each prints its full usage with `--skill`.
