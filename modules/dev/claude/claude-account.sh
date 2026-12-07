#!/usr/bin/env bash
# Starts Claude Code under the account its directory belongs to, and refuses
# to start in a directory the accounts file does not list.
#
#   claude-account.sh ACCOUNTS CLAUDE [ARGS...]
#
# Claude Code has no per-directory accounts, only one login per config dir, so
# the account is picked by setting CLAUDE_CONFIG_DIR before it starts.
# CLAUDE_ACCOUNT (a config dir, or `default`) overrides the lookup.
set -euo pipefail

accounts=$1
claude=$2
shift 2

# Prints the account of the longest listed directory containing $1.
lookup() {
  local dir=$1 prefix account best='' len=-1
  while read -r prefix account; do
    [[ -z $prefix || $prefix == \#* ]] && continue
    prefix=$(realpath -m "${prefix/#\~/$HOME}")
    if [[ $dir == "$prefix" || $dir == "$prefix"/* ]] && ((${#prefix} > len)); then
      best=$account
      len=${#prefix}
    fi
  done <"$accounts"
  [[ -n $best ]] && printf '%s\n' "$best"
}

account=${CLAUDE_ACCOUNT:-}
if [[ -z $account ]]; then
  # A worktree belongs to its repository, wherever it was checked out.
  if repo=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
    account=$(lookup "$(realpath -m "$repo")") || account=''
  fi
  if [[ -z $account ]]; then
    account=$(lookup "$(pwd -P)") || account=''
  fi
fi

case $account in
  '')
    case ${1:-} in
      -v | --version | -h | --help) exec "$claude" "$@" ;;
    esac
    cat >&2 <<EOF
claude: $(pwd -P) is not assigned to an account.
Add it to $accounts, or pick one for this run:
  CLAUDE_ACCOUNT=default claude          (personal)
  CLAUDE_ACCOUNT=~/.claude-work claude
EOF
    exit 1
    ;;
  default) unset CLAUDE_CONFIG_DIR ;;
  *) export CLAUDE_CONFIG_DIR=${account/#\~/$HOME} ;;
esac

exec "$claude" "$@"
