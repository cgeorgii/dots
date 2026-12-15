# SSH_ASKPASS for ssh and ssh-agent. Confirmation dialogs focus "Deny" so a
# stray Enter doesn't approve a signature, and show what asked for the key,
# as left by ssh-keepassxc-unlock.sh: ssh-agent itself only knows the key.

request="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/ssh-request"

escape() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }

case "${SSH_ASKPASS_PROMPT:-}" in
  confirm)
    # ssh-agent asks "Allow use of key COMMENT?\nKey fingerprint SHA256:….",
    # sometimes followed by more lines.
    key=$(sed -n '1s/^Allow use of key \(.*\)?$/\1/p' <<<"$1")
    fp=$(sed -n '2s/^Key fingerprint \(.*\)\.$/\1/p' <<<"$1")
    if [ -z "$key" ]; then
      text=$(escape <<<"$1")
    else
      text="Allow the <b>$(escape <<<"$key")</b> key?"
      # Only trust a description written in the last two minutes, so a stale
      # one never labels a request it didn't come from.
      if [ -n "$(find "$request" -mmin -2 2>/dev/null)" ]; then
        text="$text

<b>$(head -n1 "$request" | escape)</b>
$(tail -n +2 "$request" | escape)"
      fi
      extra=$(tail -n +3 <<<"$1")
      [ -n "$extra" ] && text="$text

$(escape <<<"$extra")"
      text="$text

<small>$(escape <<<"$fp")</small>"
    fi
    exec zenity --question --title "SSH key use" --text "$text" \
      --ok-label Allow --cancel-label Deny --default-cancel
    ;;
  none)
    exec zenity --info --title "SSH" --text "$1" --no-markup
    ;;
  *)
    exec zenity --entry --hide-text --title "SSH" --text "$1" --no-markup
    ;;
esac
