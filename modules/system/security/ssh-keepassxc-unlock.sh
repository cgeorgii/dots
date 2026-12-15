#!/usr/bin/env bash
# Run from ssh_config `Match exec`. Notifies what is about to use the agent, and
# leaves the same description in $request for the askpass dialog, so
# KeePassXC's Allow/Deny prompt has context. If KeePassXC's keys aren't in the
# agent (locked or not running), also opens KeePassXC's unlock dialog and waits
# until it loads them. Always exits 1 so the Match block never applies.
#
# Usage: ssh-keepassxc-unlock [user@host]

db="$HOME/Dropbox/Apps/Keepass2Android/passbook.kdbx"
request="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/ssh-request"
timeout=60
dest="${1:-}"

[ -n "$WAYLAND_DISPLAY" ] || exit 1

# ssh-add -l: 0 = keys loaded, 1 = agent empty, 2 = no agent
ssh-add -l >/dev/null 2>&1
[ $? -eq 2 ] && exit 1

# KeePassXC counts as unlocked when the agent holds one of the keys whose
# public half is in ~/.ssh (see [file:docs/manual/src/ssh-keys.md]). A key
# left in the agent by an entry without "remove on lock" doesn't count.
keepassxc_keys_loaded() {
  local pubs=("$HOME"/.ssh/*.pub) loaded
  loaded=$(ssh-add -L 2>/dev/null) || return 1
  [ -e "${pubs[0]}" ] || return 0
  cut -d' ' -f1,2 "${pubs[@]}" | grep -qxF -f - <(cut -d' ' -f1,2 <<<"$loaded")
}

# A process's name without its Nix wrapper: .claude-wrapped -> claude.
name() {
  local argv0
  argv0=$(ps -o args= -p "$1" | awk '{print $1}')
  argv0=${argv0##*/}
  argv0=${argv0#.}
  printf '%s' "${argv0%-wrapped}"
}

# A process's command line with store paths cut down to file names and $HOME
# to ~.
command_line() {
  local args rest
  args=$(ps -o args= -p "$1")
  rest=""
  [[ $args == *" "* ]] && rest=" ${args#* }"
  printf '%s%s' "$(name "$1")" "$rest" |
    sed -E "s#/nix/store/[^ ]*/##g; s#$HOME#~#g" | cut -c1-100
}

is_shell() { case "$1" in sh | bash | zsh | dash | fish) return 0 ;; esac; return 1; }

# What the ssh run is for, where it runs, and who started it. Sets title,
# target, cwd and by.
describe() {
  local pid=$$ parent args pack repo p n host
  while [ "$pid" -gt 1 ] && [ "$(ps -o comm= -p "$pid")" != ssh ]; do
    pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
  done
  [ "$pid" -gt 1 ] || return

  parent=$(ps -o ppid= -p "$pid" | tr -d ' ')
  args=$(ps -o args= -p "$pid")
  host=${dest#git@}

  # The command: `git push origin main` rather than the ssh line git runs,
  # but ssh's own line when it was typed at a shell.
  if is_shell "$(name "$parent")"; then
    title=$(command_line "$pid")
  else
    title=$(command_line "$parent")
  fi

  # git talks to the server through a pack command naming the repository.
  pack=$(grep -oE "git-(upload|receive)-pack '[^']*'" <<<"$args")
  if [ -n "$pack" ]; then
    repo=${pack#*\'}
    repo=${repo%\'}
    repo=${repo#/}
    target="$host:${repo%.git}"
  else
    target=$host
  fi

  cwd=$(readlink "/proc/$pid/cwd")
  cwd=${cwd/#$HOME/\~}

  # Who: the first ancestor that isn't plumbing. Reaching the terminal means
  # it was typed by hand.
  p=$parent
  while [ "$p" -gt 1 ]; do
    n=$(name "$p")
    case "$n" in
      sh | bash | zsh | dash | fish | git | git-* | env | timeout | xargs | nix | direnv) ;;
      *) break ;;
    esac
    p=$(ps -o ppid= -p "$p" | tr -d ' ')
  done
  case "$n" in
    claude) by="Claude Code" ;;
    nvim) by="Neovim" ;;
    herdr* | kitty | foot | alacritty | systemd | niri | "") by="you, in a terminal" ;;
    *) by=$n ;;
  esac
}

title="ssh" target=${dest#git@} cwd="" by=""
describe

body="to $target"
[ -n "$cwd" ] && body="$body
in $cwd"
[ -n "$by" ] && body="$body
by $by"

printf '%s\n%s\n' "$title" "$body" >"$request"

escaped=$(printf '%s' "$body" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')

if keepassxc_keys_loaded; then
  notify-send -a ssh -i dialog-password "SSH: $title" "$escaped" 2>/dev/null
  exit 1
fi

echo "ssh: KeePassXC is locked, unlock it..." >&2
notif=$(notify-send -p -a ssh -i dialog-password -t $((timeout * 1000)) \
  "SSH: $title" "$escaped" 2>/dev/null)

# Remember where ssh was started from, to return there once unlocked.
prev=$(niri msg --json focused-window 2>/dev/null | jq -r '.id // empty')

setsid -f keepassxc "$db" >/dev/null 2>&1

close_notif() {
  [ -n "$notif" ] && busctl --user call org.freedesktop.Notifications \
    /org/freedesktop/Notifications org.freedesktop.Notifications \
    CloseNotification u "$notif" >/dev/null 2>&1
}

# Wayland won't let KeePassXC raise itself; ask niri to focus it (it may still
# be starting up).
for _ in $(seq 20); do
  id=$(niri msg --json windows 2>/dev/null |
    jq -r 'first(.[] | select(.app_id == "org.keepassxc.KeePassXC") | .id) // empty')
  if [ -n "$id" ]; then
    niri msg action focus-window --id "$id" >/dev/null 2>&1
    break
  fi
  sleep 0.25
done

for _ in $(seq $((timeout * 2))); do
  sleep 0.5
  if keepassxc_keys_loaded; then
    close_notif
    [ -n "$prev" ] && niri msg action focus-window --id "$prev" >/dev/null 2>&1
    exit 1
  fi
done

echo "ssh: timed out waiting for KeePassXC" >&2
exit 1
