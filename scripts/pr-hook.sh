#!/bin/sh
# PostToolUse hook on Bash: after `gh pr create` or `glab mr create` it writes the number from the
# URL the command printed into the status line PR cache, so the label shows on the next render
# instead of after the next gh/glab check. The branch is --head/-H (gh) or --source-branch/-s (glab)
# when the command names it, else the branch of the session cwd when its origin is the repo of the
# URL; otherwise nothing is written. The state is draft with --draft/-d, else pending (a later check
# corrects it). Any other Bash command whose output has a PR or MR URL (an API call, a script, gh pr
# view) marks the cache entries of that repo as due, so the next render checks them again instead of
# after the 5-minute TTL. Prints nothing and always exits 0: a hook must not disturb the session.
set -f
command -v jq > /dev/null 2>&1 || exit 0
input=$(cat)
case "$input" in
  *"/pull"*|*"merge_requests"*) ;;
  *) exit 0 ;;
esac
cmd=$(printf '%s' "$input" | jq -r 'select(.tool_name == "Bash") | .tool_input.command // empty' 2> /dev/null)
[ -n "$cmd" ] || exit 0
out=$(printf '%s' "$input" | jq -r '.tool_response | if type == "object" then [.stdout, .stderr] | map(strings) | join("\n") else tostring end' 2> /dev/null)
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty' 2> /dev/null)

# the PR and MR URLs in the output (escaped JSON slashes undone)
urls=$(printf '%s\n' "$out" | sed 's#\\/#/#g' | grep -Eo 'https://[A-Za-z0-9.-]+/[A-Za-z0-9_./-]+/(pull|-/merge_requests)/[0-9]+')
[ -n "$urls" ] || exit 0
cache="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/cc-stln/state/pr-cache"
now=$(date +%s)

# <key> <kind> of a URL, the key as the status line builds it (owner/repo, gl:<host>/<path>);
# false for a URL of neither
url_key() {
  case "$1" in
    https://github.com/*/pull/*) key=${1#https://github.com/} key=${key%/pull/*} kind=gh ;;
    */-/merge_requests/*) key=${1#https://} key="gl:${key%/-/merge_requests/*}" kind=gl ;;
    *) return 1 ;;
  esac
  case "$key" in */*/*) [ "$kind" = gl ] ;; esac
}

case "$cmd" in
  *"gh pr create"*|*"glab mr create"*) ;;
  *)
    keys=""
    for u in $urls; do url_key "$u" && keys="$keys $key"; done
    [ -n "$keys" ] && [ -f "$cache" ] || exit 0
    # stamped 10 minutes back: past the TTL, but inside the week pr_store keeps
    { t=$(mktemp "$cache.XXXXXX") &&
      LC_ALL=C awk -v ks="$keys" -v due=$(( now - 600 )) \
        'BEGIN { n = split(ks, a, " "); for (i = 1; i <= n; i++) k[a[i]] = 1 }
         ($1 in k) && $3 > due { $3 = due } { print }' "$cache" > "$t" &&
      mv -f "$t" "$cache"; } 2> /dev/null || rm -f "$t" 2> /dev/null
    exit 0 ;;
esac

# the last URL: <key> <number>
url=$(printf '%s\n' "$urls" | tail -n 1)
url_key "$url" || exit 0
num=${url##*/}

# words of the command after "gh pr create" / "glab mr create" (quotes are not tracked)
args=${cmd#*" pr create"}
[ "$kind" = gl ] && args=${cmd#*" mr create"}
branch="" state=pending prev=""
for w in $args; do
  case "$prev" in
    --head|-H) [ "$kind" = gh ] && branch=$w ;;
    --source-branch|-s) [ "$kind" = gl ] && branch=$w ;;
  esac
  case "$w" in
    --head=*) [ "$kind" = gh ] && branch=${w#--head=} ;;
    --source-branch=*) [ "$kind" = gl ] && branch=${w#--source-branch=} ;;
    --draft|-d) state=draft ;;
  esac
  prev=$w
done
branch=${branch#*:}
if [ -z "$branch" ] && [ -n "$cwd" ]; then
  origin=$(git -C "$cwd" --no-optional-locks remote get-url origin 2> /dev/null)
  path=${key#gl:}
  [ "$kind" = gl ] && path=${path#*/}
  case "$origin" in
    *[:/]"$path"|*[:/]"$path".git) branch=$(git -C "$cwd" --no-optional-locks branch --show-current 2> /dev/null) ;;
  esac
fi
case "$branch" in ''|*[!A-Za-z0-9._/-]*) exit 0 ;; esac

# the same write as pr_store in the status line: one line per key and branch, a week of history
{ mkdir -p "${cache%/*}" && t=$(mktemp "$cache.XXXXXX") &&
  { [ -f "$cache" ] && LC_ALL=C awk -v s="$key" -v b="$branch" -v now="$now" \
      '!($1 == s && $2 == b) && now - $3 < 604800' "$cache"
    printf '%s %s %s %s %s\n' "$key" "$branch" "$now" "$num" "$state"; } > "$t" &&
  mv -f "$t" "$cache"; } 2> /dev/null || rm -f "$t" 2> /dev/null
exit 0
