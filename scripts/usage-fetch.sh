#!/bin/sh
# Refreshes ~/.claude/cc-stln/usage-cache.json: the monthly spend behind the used: line of statusline.sh
# (Enterprise/Team accounts) and the model-scoped weekly limits behind the lines under week
# (Pro/Max). statusline.sh starts it in the background when the cache is older than 15 minutes.
# macOS only: the OAuth token of Claude Code is read from the login keychain.
# Every attempt leaves "<epoch> <result>" in cc-stln/state/usage-fetch (ok, http-403, no-token,
# ...), never the token or the response, so a failure shows without running this by hand.
claude_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
cache="$claude_dir/cc-stln/usage-cache.json"
state_dir="$claude_dir/cc-stln/state"
status="$state_dir/usage-fetch"
now=$(date +%s)
tmp=""

# "<epoch> <result>" via a temp file and mv
mark() {
  { mkdir -p "$state_dir" && printf '%s %s\n' "$now" "$1" > "$status.$$" &&
    mv -f "$status.$$" "$status"; } 2>/dev/null || rm -f "$status.$$" 2>/dev/null
}

# the exit code says whether the cache was written
finish() {
  [ -n "$tmp" ] && rm -f "$tmp" "$tmp.json"
  mark "$1"
  [ "$1" = ok ]
  exit
}

# one attempt per 15 minutes, failed ones too: every render of a stale cache starts this script
last=0
[ -f "$status" ] && read -r last _ < "$status" 2>/dev/null
case "$last" in ''|*[!0-9]*|?????????????*) last=0 ;; esac
[ $(( now - last )) -ge 0 ] && [ $(( now - last )) -lt 900 ] && exit 0
# recorded before the keychain and the network (up to 10 s), so the renders in between start
# no second fetcher; "started" stays only when the script was killed
mark started

# a custom config dir has its own keychain entry under a name this script cannot derive; the
# default entry may belong to another account, whose spend must not land in this cache
[ "$claude_dir" = "$HOME/.claude" ] || finish custom-config-dir
command -v security > /dev/null 2>&1 && command -v curl > /dev/null 2>&1 &&
  command -v jq > /dev/null 2>&1 || finish missing-tool

token=$(security find-generic-password -s "Claude Code-credentials" -w 2>/dev/null |
  jq -r '.claudeAiOauth.accessToken | strings' 2>/dev/null)
# only characters that cannot end the quoted string of the curl config line below
case "$token" in ''|*[!A-Za-z0-9._~+/=-]*) finish no-token ;; esac

tmp=$(mktemp "$cache.XXXXXX" 2>/dev/null) || { tmp=""; finish no-temp-file; }
# the token goes to curl on stdin (printf is a builtin), so it never shows in a process list
code=$(printf 'header = "Authorization: Bearer %s"\n' "$token" |
  curl -sS --max-time 10 --config - -A claude-statusline -H 'Accept: application/json' \
    -H 'anthropic-beta: oauth-2025-04-20' -o "$tmp" -w '%{http_code}' \
    https://api.anthropic.com/api/oauth/usage 2>/dev/null)
case "$code" in 200) ;; [0-9][0-9][0-9]) finish "http-$code" ;; *) finish curl-error ;; esac

# only the spend and the model-scoped weekly limits (display_name, percent, resets_at) are kept;
# a response with neither a spend nor a "limits" array leaves the old cache in place; an array
# without such a limit empties the old ones (the model line goes away). Without "limits", or with
# other shapes than an array, the cache is the one of before: {"timestamp", "data": {"spend"}}
jq -c --argjson now "$now" '
  (.spend | type == "object") as $s |
  [(.limits | arrays)[] | objects | select(.kind == "weekly_scoped") |
    (.scope | objects | .model | objects | .display_name | strings | select(length > 0)) as $n |
    {display_name: $n, percent, resets_at}] as $l |
  select($s or (.limits | type == "array")) |
  {timestamp: ($now * 1000), data: ((if $s then {spend} else {} end) + (if ($l | length) > 0 then {limits: $l} else {} end))}' \
  "$tmp" > "$tmp.json" 2>/dev/null && [ -s "$tmp.json" ] && mv -f "$tmp.json" "$cache" || finish bad-response
finish ok
