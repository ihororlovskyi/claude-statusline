#!/bin/bash
# Snapshot tests: render every payload in cases/ and compare it with expected/<name>.txt.
# panel-* cases go to the agent panel script, the rest to the main status line.
# cache-* cases get a config dir with a fresh usage-cache.json and no skills (stale-* a three-day-old
# one, notime-* one without a timestamp); after the cases usage-fetch.sh runs against security and
# curl stubs; every case runs at a
# fixed now, 2026-10-20 12:00 UTC (a date stub answers "date +%s"); @repo@ in a payload
# is replaced with a scratch git repo on branch "feature" with an untracked file, and @tmp@ in a
# payload, transcript, script a transcript runs (*.py) or seed with the dir of the other scratch
# repos (session-repos cases).
# cases/<name>.state, cases/<name>.repos and cases/<name>.rewind, if present, seed
# cc-stln/state/<session_id>, <session_id>.repos and <session_id>.rewind of the case before it
# runs; @line1@ in a seed is the byte size of the first
# line of the case transcript. gh is a stub that fails, so no case reaches the network.
# cc-stln/state/rate-limits (account-wide) is removed before every case and seeded from
# cases/<name>.limits; limits-* cases append its content after the render to their snapshot.
# Usage: bash tests/run.sh [--update]   (--update rewrites the snapshots after an intended change)
cd "$(dirname "$0")" || exit 1
# fixed timezone for reset times; no global or system git config (status.showUntrackedFiles=no
# would hide the dirty mark of the scratch repo)
export TZ=UTC GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
# the width of the developer's terminal must not reach the cases: only cases/<name>.columns sets it
unset COLUMNS
esc=$(printf '\033')

# the cache must be fresh and the repo has an absolute path, so both are built per run;
# physical, as git prints repo roots with symlinks resolved (/var -> /private/var on macOS)
tmp=$(cd "$(mktemp -d)" && pwd -P) || exit 1
trap 'rm -rf "$tmp"' EXIT
git init -q -b feature "$tmp/repo" && touch "$tmp/repo/untracked" || exit 1
# repos the session-repos transcripts edit: <dir> <branch> <origin>
while read -r d b url; do
  git init -q -b "$b" "$tmp/$d" || exit 1
  [ "$url" = "-" ] || git -C "$tmp/$d" remote add origin "$url" || exit 1
done <<REPOS
app feature git@github.com:acme/app.git
sib dev git@github.com:acme/lib.git
other dev https://github.com/sentimony/skills.git
plain main -
extra main git@github-work:acme/extra.git
wip dev git@github.com:acme/wip.git
detached main git@github.com:acme/detached.git
fetched main git@github.com:acme/fetched.git
glopen feat git@gitlab.example.com:grp/sub/proj.git
glnone feat2 https://git.corp.example/grp/two.git
glunpushed feat3 ssh://git@gitlab.example.com:2222/grp/three.git
gldefault main git@gitlab.example.com:grp/four.git
glmerged feat5 git@gitlab.example.com:grp/five.git
glunknown feat6 git@gitlab.example.com:grp/six.git
REPOS
# GitLab repos: a pushed branch is a remote-tracking ref (made by hand, no server)
for d in glnone gldefault; do
  GIT_AUTHOR_DATE=2026-01-01T00:00:00Z GIT_COMMITTER_DATE=2026-01-01T00:00:00Z \
    git -C "$tmp/$d" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init &&
    git -C "$tmp/$d" update-ref "refs/remotes/origin/$(git -C "$tmp/$d" symbolic-ref --short HEAD)" HEAD || exit 1
done
touch "$tmp/sib/untracked"
# a fetch leaves FETCH_HEAD (a trace of change for a repo only Bash commands named)
touch "$tmp/fetched/.git/FETCH_HEAD"
# a fixed date and author keep the short hash of the detached HEAD stable
GIT_AUTHOR_DATE=2026-01-01T00:00:00Z GIT_COMMITTER_DATE=2026-01-01T00:00:00Z \
  git -C "$tmp/detached" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init &&
  git -C "$tmp/detached" checkout -q --detach || exit 1
ln -s "$tmp/sib" "$tmp/link-sib" && mkdir "$tmp/nogit" || exit 1
# dir-* cases: a cwd in a subfolder of the scratch repo and in a worktree of another repo
mkdir -p "$tmp/repo/sub/deep" && git -C "$tmp/detached" worktree add -q -b wt "$tmp/wt-tree" &&
  mkdir "$tmp/wt-tree/sub" || exit 1
# repos-merged case: linked worktrees of "detached" whose branches have a merged PR in the cache:
# a clean one, one with an untracked file, and one removed after the merge (kept in the state)
D="$tmp/detached"
git -C "$D" worktree add -q -b done "$tmp/wt-done" &&
  git -C "$D" worktree add -q -b done2 "$tmp/wt-done-dirty" &&
  touch "$tmp/wt-done-dirty/untracked" &&
  git -C "$D" worktree add -q -b done3 "$tmp/wt-gone" &&
  git -C "$D" worktree remove --force "$tmp/wt-gone" || exit 1
mkdir "$tmp/bin" && printf '#!/bin/sh\nexit 1\n' > "$tmp/bin/gh" && chmod +x "$tmp/bin/gh" &&
  cp "$tmp/bin/gh" "$tmp/bin/glab" || exit 1
printf '#!/bin/sh\n[ "$*" = +%%s ] && [ -n "$FAKE_NOW" ] && exec echo "$FAKE_NOW"\nexec /bin/date "$@"\n' > "$tmp/bin/date" &&
  chmod +x "$tmp/bin/date" || exit 1
export PATH="$tmp/bin:$PATH"
# transcripts may name @tmp@ paths, so they are read from a substituted copy
cp -R fixtures/transcripts "$tmp/transcripts" || exit 1
find "$tmp/transcripts" \( -name '*.jsonl' -o -name '*.py' \) -exec sed -i '' "s#@tmp@#$tmp#g" {} + || exit 1
mkdir -p "$tmp/cache-config/cc-stln"
# a copy: cases with a session_id write cc-stln/state/ into the config dir
cp -R fixtures/config "$tmp/config" || exit 1
# projects live in the scratch dir: the memory estimate walks up from the project dir, and inside
# this checkout it would reach the repo's own CLAUDE.md
cp -R fixtures/project "$tmp/project" && cp -R fixtures/memory "$tmp/memory" || exit 1
# mem-* cases: their own config dir and home (for @~/ imports), and MEMORY.md of auto memory,
# whose dir is named after the scratch path: <project> <lines> <bytes per line>
cp -R fixtures/mem-config "$tmp/mem-config" && cp -R fixtures/mem-home "$tmp/home" || exit 1
# the same letters and digits as the script: Claude Code keeps only [a-zA-Z0-9] in the dir name,
# so "café" ends in "caf-" (mem-* cases run in a UTF-8 locale, where a range would keep "é")
alnum=ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789
accent=$(jq -rn '"caf\u00e9"') && cp -R fixtures/memory/accent "$tmp/memory/$accent" || exit 1
long=$(printf '%0250d' 0 | tr 0 x) && cp -R fixtures/memory/cache-long "$tmp/memory/$long" || exit 1
# a project whose CLAUDE.md is a directory and CLAUDE.local.md a FIFO (awk would wait on it
# forever), and an import over the 4 MiB limit
mkdir "$tmp/memory/special/CLAUDE.md" && mkfifo "$tmp/memory/special/CLAUDE.local.md" || exit 1
awk 'BEGIN { s = sprintf("%79s", ""); gsub(/ /, "x", s); for (i = 0; i < 56000; i++) print s }' \
  > "$tmp/memory/huge/big.md" || exit 1
while read -r p n w; do
  m="$tmp/mem-config/projects/${p//[!$alnum]/-}/memory"
  mkdir -p "$m" && awk -v n="$n" -v w="$w" 'BEGIN {
    for (i = 1; i <= n; i++) { s = sprintf("- note %03d", i); while (length(s) < w - 1) s = s " text"; print substr(s, 1, w - 1) }
  }' > "$m/MEMORY.md" || exit 1
done <<AUTO
$tmp/memory/auto-lines 250 40
$tmp/memory/auto-bytes 150 300
$tmp/memory/auto-off 75 40
$tmp/detached 30 30
$tmp/memory/caf- 40 30
AUTO
# PRs of the scratch repos, fresh so no case refreshes them
now=$(date +%s)
mkdir -p "$tmp/config/cc-stln/state" && cat > "$tmp/config/cc-stln/state/pr-cache" <<PRS || exit 1
acme/app feature $now 7 pending
acme/lib dev $now 5 approved
sentimony/skills dev $now 109 merged
acme/extra main $now 3 closed
acme/wip dev $now 12 draft
gl:gitlab.example.com/grp/sub/proj feat $now 9 pending
gl:git.corp.example/grp/two feat2 $now - -
gl:gitlab.example.com/grp/three feat3 $now - -
gl:gitlab.example.com/grp/four main $now - -
gl:gitlab.example.com/grp/five feat5 $now 4 merged
gl:gitlab.example.com/grp/six feat6 $now ? ?
acme/detached done $now 21 merged
acme/detached done2 $now 22 merged
acme/detached done3 $now 23 merged
PRS
printf '{"timestamp":%s000,"data":{"spend":{"used":{"amount_minor":12345,"exponent":2},"limit":{"amount_minor":50000,"exponent":2},"percent":25}}}\n' \
  "$(date +%s)" > "$tmp/cache-config/cc-stln/usage-cache.json"
# stale-* cases: the same cache written three days before the fixed now; notime-* cases: one
# without a timestamp, whose age is unknown
mkdir -p "$tmp/stale-config/cc-stln" "$tmp/notime-config/cc-stln" || exit 1
printf '{"timestamp":%s000,"data":{"spend":{"used":{"amount_minor":12345,"exponent":2},"limit":{"amount_minor":50000,"exponent":2},"percent":25}}}\n' \
  "$(( 1792497600 - 3 * 86400 ))" > "$tmp/stale-config/cc-stln/usage-cache.json"
printf '{"data":{"spend":{"used":{"amount_minor":12345,"exponent":2},"limit":{"amount_minor":50000,"exponent":2},"percent":25}}}\n' \
  > "$tmp/notime-config/cc-stln/usage-cache.json"
# nolimit-* cases: a fresh cache of an account without a spend limit
mkdir -p "$tmp/nolimit-config/cc-stln" || exit 1
printf '{"timestamp":%s000,"data":{"spend":{"used":{"amount_minor":0,"exponent":2},"limit":null,"percent":null,"enabled":false}}}\n' \
  "$(date +%s)" > "$tmp/nolimit-config/cc-stln/usage-cache.json"
# the stale cache makes the status line start the fetcher: a stub that leaves a marker
printf '#!/bin/sh\ntouch "$CLAUDE_CONFIG_DIR/fetch-ran"\n' > "$tmp/stale-config/cc-stln/usage-fetch.sh" || exit 1
# fable-* cases (Pro/Max, model-scoped weekly limits): the cache of cases/<name>.cache, where @ts@
# is a minute before the fixed now and @old@ three days; its own fetcher stub adds a line to
# fetch-runs, so the cases that must (no cache, a stale one) and must not start it are told apart
mkdir -p "$tmp/fable-config/cc-stln" || exit 1
printf '#!/bin/sh\necho run >> "$CLAUDE_CONFIG_DIR/fetch-runs"\n' > "$tmp/fable-config/cc-stln/usage-fetch.sh" || exit 1

update=""
[ "$1" = "--update" ] && update=1
fail=0
for f in cases/*.json; do
  name=$(basename "$f" .json)
  script=statusline.sh
  # skills come from fixtures, not the real ~/.claude
  config="$tmp/config" home=$HOME lc=${LC_ALL:-}
  # sh-* and panel-sh-* cases run as /bin/sh, whose echo expands backslash escapes on macOS
  shell=bash
  case "$name" in sh-*|panel-sh-*) shell=/bin/sh ;; esac
  case "$name" in
    panel-*) script=subagent-statusline.sh ;;
    cache-*) config="$tmp/cache-config" ;;
    stale-*) config="$tmp/stale-config" ;;
    notime-*) config="$tmp/notime-config" ;;
    nolimit-*) config="$tmp/nolimit-config" ;;
    fable-*) config="$tmp/fable-config"
      rm -f "$config/cc-stln/usage-cache.json"
      [ -f "cases/$name.cache" ] && sed -e "s#@ts@#$(( 1792497600 * 1000 - 60000 ))#" \
        -e "s#@old@#$(( (1792497600 - 3 * 86400) * 1000 ))#" "cases/$name.cache" > "$config/cc-stln/usage-cache.json" ;;
    mem-*) config="$tmp/mem-config" home="$tmp/home" lc=en_US.UTF-8 ;;
  esac
  # jq --arg keeps the substituted path valid JSON whatever characters $TMPDIR has
  payload=$(jq -c --arg repo "$tmp/repo" --arg tmp "$tmp" \
    'walk(if . == "@repo@" then $repo elif type == "string" then gsub("@tmp@"; $tmp) else . end)' "$f") || exit 1
  # cases/<name>.tok seeds the total tokens state of the case transcript: @fp@ is the cksum of its
  # first 256 bytes, @line1@ the size of its first line
  # the state of a transcript shared by cases must not carry over from the case before
  rm -f "$config/cc-stln/state"/tok-*
  if [ -f "cases/$name.tok" ]; then
    tp=$(printf '%s' "$payload" | jq -r .transcript_path)
    fp=$(head -c 256 "$tp" | cksum); fp=${fp%% *}
    tk=$(printf '%s' "$tp" | cksum); tk=${tk%% *}
    line1=$(head -n 1 "$tp" | wc -c | tr -d ' ')
    mkdir -p "$config/cc-stln/state" &&
      sed -e "s#@fp@#$fp#g" -e "s#@line1@#$line1#g" "cases/$name.tok" > "$config/cc-stln/state/tok-$tk" || exit 1
  fi
  for ext in state repos rewind; do
    [ -f "cases/$name.$ext" ] || continue
    sid=$(printf '%s' "$payload" | jq -r .session_id)
    line1=$(head -n 1 "$(printf '%s' "$payload" | jq -r .transcript_path)" 2>/dev/null | wc -c | tr -d ' ')
    target="$config/cc-stln/state/$sid"
    [ "$ext" = state ] || target="$target.$ext"
    mkdir -p "$config/cc-stln/state" &&
      sed -e "s#@tmp@#$tmp#g" -e "s#@line1@#$line1#g" "cases/$name.$ext" > "$target" || exit 1
  done
  # cases/<name>.mem seeds the memory estimate cache of the case project; with cases/<name>.warm
  # the case renders once first and its cached total becomes 300000 bytes, so the snapshot shows
  # whether the cache was read
  pd=$(printf '%s' "$payload" | jq -r '.workspace.project_dir // .cwd // ""')
  key=${pd//[!$alnum]/-}
  if [ ${#key} -gt 200 ]; then ck=$(printf '%s' "$pd" | cksum); key="${key:0:200}-${ck%% *}"; fi
  mem_cache="$config/cc-stln/state/mem-$key"
  if [ -f "cases/$name.mem" ]; then
    mkdir -p "$config/cc-stln/state" && sed "s#@tmp@#$tmp#g" "cases/$name.mem" > "$mem_cache" || exit 1
  fi
  if [ -f "cases/$name.warm" ]; then
    printf '%s' "$payload" | CLAUDE_CONFIG_DIR="$config" HOME="$home" LC_ALL="$lc" "$shell" "../scripts/$script" > /dev/null &&
      sed -i '' 's/^v2 .*/v2 300000/' "$mem_cache" || exit 1
  fi
  # the rate limits cache is shared by all sessions: no case may see the one an earlier case wrote
  limits="$config/cc-stln/state/rate-limits"
  rm -f "$limits"
  if [ -f "cases/$name.limits" ]; then
    mkdir -p "$config/cc-stln/state" && cp "cases/$name.limits" "$limits" || exit 1
  fi
  # cases/<name>.version is the content of the statusline-version file (the version install.sh
  # wrote), cases/<name>.columns the COLUMNS Claude Code sets; neither file: no version, no COLUMNS
  rm -f "$config/cc-stln/version"
  [ -f "cases/$name.version" ] && mkdir -p "$config/cc-stln" && cp "cases/$name.version" "$config/cc-stln/version"
  cols=""
  [ -f "cases/$name.columns" ] && cols=$(cat "cases/$name.columns")
  # the rest: bar measures today's date against the billing month, so its text and the padding that
  # right-aligns the version are masked; the version itself (name, color, digits) stays in the snapshot
  actual=$(printf '%s' "$payload" | env ${cols:+COLUMNS="$cols"} CLAUDE_CONFIG_DIR="$config" HOME="$home" LC_ALL="$lc" FAKE_NOW=1792497600 "$shell" "../scripts/$script" |
    sed -E -e "s/(rest:).*($esc\\[0;36mcc-stln.*)/\\1 <date-dependent> \\2/" -e t -e 's/(rest:).*/\1 <date-dependent>/')
  case "$name" in
    limits-*) actual=$(printf '%s\nrate-limits: %s' "$actual" "$(cat "$limits" 2>/dev/null || echo none)") ;;
  esac
  expected="expected/$name.txt"
  if [ -n "$update" ]; then
    printf '%s\n' "$actual" > "$expected"
    echo "updated $name"
  elif out=$(printf '%s\n' "$actual" | diff -u "$expected" - 2>&1); then
    echo "ok      $name"
  else
    echo "FAIL    $name"
    printf '%s\n' "$out" | cat -v
    fail=1
  fi
done

# the stale-* case started the fetcher stub in the background
i=0; while [ ! -e "$tmp/stale-config/fetch-ran" ] && [ $i -lt 20 ]; do sleep 0.1; i=$(( i + 1 )); done
if [ -e "$tmp/stale-config/fetch-ran" ]; then echo "ok      usage-fetch-started"; else echo "FAIL    usage-fetch-started"; fail=1; fi

# the fable-* cases without a cache (fable-nocache) and with a stale one (fable-stale) started the
# fetcher of a Pro/Max account; the ones with a fresh cache did not
i=0; while [ "$(cat "$tmp/fable-config/fetch-runs" 2>/dev/null | wc -l | tr -d ' ')" -lt 2 ] && [ $i -lt 20 ]; do sleep 0.1; i=$(( i + 1 )); done
sleep 0.3
check() {
  if [ "$2" = "$3" ]; then echo "ok      $1"; else echo "FAIL    $1"; printf '  got:  %s\n  want: %s\n' "$2" "$3"; fail=1; fi
}
check usage-fetch-started-max "$(cat "$tmp/fable-config/fetch-runs" 2>/dev/null | wc -l | tr -d ' ')" 2

# usage-fetch.sh against security and curl stubs: no keychain and no network. The curl stub
# records its arguments, stdin and the attempt record it runs under, writes $CURL_BODY to the -o
# file and prints $CURL_CODE
fh="$tmp/fetch-home" fb="$tmp/fetch-bin"
mkdir -p "$fh/.claude" "$fb" || exit 1
printf '#!/bin/sh\necho %s\n' "'{\"claudeAiOauth\":{\"accessToken\":\"tok-SECRET_1\"}}'" > "$fb/security"
cat > "$fb/curl" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" > "$CURL_LOG.argv"
cat > "$CURL_LOG.stdin"
cat "$HOME/.claude/cc-stln/state/usage-fetch" > "$CURL_LOG.seen" 2>&1
while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
printf '%s' "$CURL_BODY" > "$out"
printf '%s' "$CURL_CODE"
STUB
chmod +x "$fb/security" "$fb/curl" || exit 1
fc="$fh/.claude/cc-stln/usage-cache.json" fs="$fh/.claude/cc-stln/state/usage-fetch"
good='{"spend":{"used":{"amount_minor":100,"exponent":2},"percent":1},"other":"dropped"}'
# fetch <seconds after the fixed now> <http code> <body> [config dir]
fetch() {
  rm -f "$tmp/curl.argv" "$tmp/curl.stdin"
  env -u CLAUDE_CONFIG_DIR ${4:+CLAUDE_CONFIG_DIR="$4"} HOME="$fh" PATH="$fb:$PATH" FAKE_NOW=$(( 1792497600 + $1 )) \
    CURL_LOG="$tmp/curl" CURL_CODE="$2" CURL_BODY="$3" sh ../scripts/usage-fetch.sh
}
fetch 0 200 "$good"
check usage-fetch-cache "$(cat "$fc" 2>&1)" '{"timestamp":1792497600000,"data":{"spend":{"used":{"amount_minor":100,"exponent":2},"percent":1}}}'
check usage-fetch-status "$(cat "$fs" 2>&1)" '1792497600 ok'
check usage-fetch-in-flight "$(cat "$tmp/curl.seen" 2>&1)" '1792497600 started'
check usage-fetch-token-on-stdin "$(grep -c SECRET "$tmp/curl.argv") $(cat "$tmp/curl.stdin")" '0 header = "Authorization: Bearer tok-SECRET_1"'
fetch 800 403 denied
check usage-fetch-throttled "$([ -e "$tmp/curl.argv" ] && echo called) $(cat "$fs")" ' 1792497600 ok'
before=$(cat "$fc")
fetch 1000 403 '<html>Just a moment...</html>'
check usage-fetch-403 "$(cat "$fs") $([ "$(cat "$fc")" = "$before" ] && echo cache-kept) $(ls "$fh/.claude/cc-stln" | tr '\n' ' ')" \
  '1792498600 http-403 cache-kept state usage-cache.json '
fetch 2000 200 '{"five_hour":{}}'
check usage-fetch-no-spend "$(cat "$fs") $([ "$(cat "$fc")" = "$before" ] && echo cache-kept)" '1792499600 bad-response cache-kept'
# model-scoped weekly limits: only kind weekly_scoped with a model name, three fields each, next
# to the spend; the rest of the entries and of the response is dropped
fetch 3000 200 '{"spend":{"used":{"amount_minor":100,"exponent":2},"percent":1},"limits":[{"kind":"weekly_all","group":"weekly","percent":42,"severity":"normal","resets_at":"2026-10-24T05:59:59.533031+00:00","scope":null,"is_active":false},{"kind":"weekly_scoped","group":"weekly","percent":56,"severity":"normal","resets_at":"2026-10-24T05:59:59.533206+00:00","scope":{"model":{"id":null,"display_name":"Fable"},"surface":null},"is_active":true},{"kind":"weekly_scoped","group":"weekly","percent":1,"severity":"normal","resets_at":"2026-10-24T05:59:59.533206+00:00","scope":null,"is_active":true},{"kind":"weekly_scoped","group":"weekly","percent":2,"severity":"normal","resets_at":"2026-10-24T05:59:59.533206+00:00","scope":{"model":{"id":null,"display_name":""},"surface":null},"is_active":true},{"kind":"weekly_scoped","group":"weekly","percent":2,"severity":"normal","resets_at":"2026-10-24T05:59:59.533206+00:00","scope":{"model":{"id":null,"display_name":5},"surface":null},"is_active":true},{"kind":"weekly_all","scope":{"model":{"display_name":"Nope"}},"percent":3},{"kind":"weekly_scoped","group":"weekly","percent":7,"severity":"normal","resets_at":"2026-12-06T05:59:59.533206+00:00","scope":{"model":{"id":null,"display_name":"Sonnet 4.5"},"surface":null},"is_active":true}],"other":"dropped"}'
check usage-fetch-limits "$(cat "$fc") $(cat "$fs") $(grep -c 'normal\|Nope\|other\|is_active' "$fc")" '{"timestamp":1792500600000,"data":{"spend":{"used":{"amount_minor":100,"exponent":2},"percent":1},"limits":[{"display_name":"Fable","percent":56,"resets_at":"2026-10-24T05:59:59.533206+00:00"},{"display_name":"Sonnet 4.5","percent":7,"resets_at":"2026-12-06T05:59:59.533206+00:00"}]}} 1792500600 ok 0'
# "limits" of another shape (not an array, or entries that are no objects) is ignored: the
# cache is the one of before, spend only
fetch 4000 200 '{"spend":{"used":{"amount_minor":100,"exponent":2},"percent":1},"limits":[1,null,"x",[],{"kind":"weekly_scoped","scope":"s"},{"kind":"weekly_scoped","scope":{"model":null}}]}'
check usage-fetch-limits-odd "$(cat "$fc") $(cat "$fs")" '{"timestamp":1792501600000,"data":{"spend":{"used":{"amount_minor":100,"exponent":2},"percent":1}}} 1792501600 ok'
fetch 5000 200 '{"spend":{"percent":1},"limits":"none"}'
check usage-fetch-limits-string "$(cat "$fc")" '{"timestamp":1792502600000,"data":{"spend":{"percent":1}}}'
# a Pro/Max response has no spend: the limits alone make a cache
fetch 6000 200 '{"limits":[{"kind":"weekly_scoped","percent":56,"resets_at":"2026-10-24T05:59:59+00:00","scope":{"model":{"display_name":"Fable"}}}]}'
check usage-fetch-limits-only "$(cat "$fc")" '{"timestamp":1792503600000,"data":{"limits":[{"display_name":"Fable","percent":56,"resets_at":"2026-10-24T05:59:59+00:00"}]}}'
# a limits array without a model-scoped one empties the cached ones (the model line goes away)
fetch 7000 200 '{"limits":[{"kind":"weekly_all","percent":42,"scope":null}]}'
check usage-fetch-limits-none "$(cat "$fc") $(cat "$fs")" '{"timestamp":1792504600000,"data":{}} 1792504600 ok'
mkdir "$tmp/fetch-custom" && fetch 0 200 "$good" "$tmp/fetch-custom"
check usage-fetch-custom-dir "$([ -e "$tmp/curl.argv" ] && echo called) $(cat "$tmp/fetch-custom/cc-stln/state/usage-fetch" 2>&1) $(ls "$tmp/fetch-custom" | tr '\n' ' ')" \
  ' 1792497600 custom-config-dir cc-stln '
# install.sh writes the version the status line draws on its last line (a clone: git describe), and
# prints no line for the file; a status line run with that file draws it
ic="$tmp/install-config"
mkdir "$ic" || exit 1
want=$(git -C .. describe --tags --always --dirty 2> /dev/null || echo "local clone")
inst_out=$(CLAUDE_CONFIG_DIR="$ic" sh ../install.sh 2> /dev/null)
check install-version-file "$(head -n 1 "$ic/cc-stln/version" 2>&1)" "$want"
check install-output-lines "$(printf '%s\n' "$inst_out" | grep -c .) $(printf '%s\n' "$inst_out" | grep -c statusline-version)" "8 0"
# an install of before v0.0.29 in the config dir itself moves into cc-stln/: caches kept, old files gone
mg="$tmp/migrate-config"
mkdir -p "$mg/statusline-state" || exit 1
echo pr > "$mg/statusline-state/pr-cache" && echo '{}' > "$mg/usage-cache.json" &&
  cp ../scripts/statusline.sh "$mg/statusline.sh" && cp ../scripts/subagent-statusline.sh "$mg/subagent-statusline.sh" &&
  cp ../scripts/usage-fetch.sh "$mg/usage-fetch.sh" && echo v0.0.28 > "$mg/statusline-version" &&
  printf '#!/bin/sh\necho mine\n' > "$mg/statusline.sh.bak" || exit 1
# a subagentStatusLine of the user's own is kept
echo '{"subagentStatusLine":{"type":"command","command":"bash ~/mine.sh"},"hooks":{"PostToolUse":[{"matcher":"Edit","hooks":[{"type":"command","command":"mine"}]}]}}' > "$mg/settings.json" || exit 1
mg_out=$(CLAUDE_CONFIG_DIR="$mg" sh ../install.sh 2> /dev/null)
check install-migrate "$(ls "$mg" | tr '\n' ' ')| $(ls "$mg/cc-stln" | tr '\n' ' ')| $(cat "$mg/cc-stln/state/pr-cache" "$mg/cc-stln/usage-cache.json" | tr '\n' ' ')| $(printf '%s\n' "$mg_out" | grep -c 'removed · success$') $(printf '%s\n' "$mg_out" | grep -c 'moved to')" \
  'cc-stln settings.json settings.json.bak statusline.sh.bak | cc-stln.sh migrations.sh pr-hook.sh state subagent.sh usage-cache.json usage-fetch.sh version | pr {} | 4 2'
check install-keep-subagent "$(jq -r .subagentStatusLine.command "$mg/settings.json")" 'bash ~/mine.sh'
check install-migrate-again "$(CLAUDE_CONFIG_DIR="$mg" sh ../install.sh 2> /dev/null | grep -c 'removed\|moved')" 0
check install-hook "$(jq -c '[.hooks.PostToolUse[] | [.matcher, (.hooks[].command | sub(".*/"; ""))]]' "$mg/settings.json")" '[["Edit","mine"],["Bash","pr-hook.sh"]]'
check install-migrate-kept "$(cat "$mg/statusline.sh.bak" | tail -n 1) $(printf '%s\n' "$mg_out" | grep -c 'statusline.sh.bak kept: not a cc-stln file')" 'echo mine 1'
# a clone past its latest tag shows that tag, the next patch release and the describe
latest=$(git -C .. describe --tags --abbrev=0 2> /dev/null)
nx=$want
[ -n "$latest" ] && [ "$want" != "$latest" ] && nx="$latest ➔ cc-stln rc-$(printf '%s' "$latest" | awk -F. -v OFS=. '{ $NF = $NF + 1; print }') ($want)"
check install-next-release "$(printf '%s\n' "$inst_out" | sed -n 's/^cc-stln \(.*\) installed · success$/\1/p')" "$nx"
nl=""
[ -n "$latest" ] && [ "$want" != "$latest" ] && nl="$latest $(printf '%s' "$latest" | awk -F. -v OFS=. '{ $NF = $NF + 1; print }')"
check install-version-next "$(sed -n 2p "$ic/cc-stln/version")" "$nl"
drawn=$(jq -c . cases/ver-week.json | CLAUDE_CONFIG_DIR="$ic" COLUMNS=200 bash "$ic/cc-stln/cc-stln.sh" 2> /dev/null |
  tail -n 1 | sed "s/$esc\\[[0-9;]*m//g" | grep -o 'cc-stln .*')
# a clone past its tag draws "rc-<next>" from the second line instead
[ -n "$nl" ] && want="next"
case "$want" in
  next) check install-version-drawn "$(printf '%s' "$drawn" | grep -c '^cc-stln ʳᶜ ᵛ[⁰¹²³⁴⁵⁶⁷⁸⁹·]*$')" "1" ;;
  *" "*) check install-version-drawn "$drawn" "" ;;
  *[!v0-9.]*) check install-version-drawn "$drawn" "cc-stln $want" ;;
  *) check install-version-drawn "${drawn%% *}" "cc-stln" ;;
esac
# gl_api (the glab call of the GitLab merge request lookup): an environment token reaches only
# gitlab.com and GITLAB_HOST (with or without a scheme); any other host gets none
mkdir "$tmp/glab-bin" || exit 1
printf '#!/bin/sh\necho "$1 $3 tok=${GITLAB_TOKEN:-none}${GITLAB_ACCESS_TOKEN:-}${OAUTH_TOKEN:-}"\n' > "$tmp/glab-bin/glab" &&
  chmod +x "$tmp/glab-bin/glab" || exit 1
sed -n '/^gl_api() {/,/^}/p' ../scripts/statusline.sh > "$tmp/gl_api.sh" || exit 1
gl() { # <GITLAB_HOST> <host>
  PATH="$tmp/glab-bin:$PATH" GITLAB_HOST="$1" GITLAB_TOKEN=a GITLAB_ACCESS_TOKEN=b OAUTH_TOKEN=c \
    sh -c '. "$1"; gl_api "$2" x' sh "$tmp/gl_api.sh" "$2"
}
check gl-api-tokens "$(gl '' gitlab.com) | $(gl '' git.corp.example) | $(gl https://git.self.example/ git.self.example) | $(gl git.self.example git.self.example) | $(gl https://git.self.example git.corp.example)" \
  'api gitlab.com tok=abc | api git.corp.example tok=none | api git.self.example tok=abc | api git.self.example tok=abc | api git.corp.example tok=none'
# pr_entry: an entry is refreshed after 5 minutes, with a PR or without; pr_fetch is a no-op, so only
# the stamp shows a refresh
git init -q -b dev "$tmp/ttl" || exit 1
{ sed -n '/^pr_store() {/,/^}/p' ../scripts/statusline.sh; sed -n '/^pr_entry() {/,/^}/p' ../scripts/statusline.sh; } > "$tmp/pr_entry.sh" || exit 1
ttl() { # <branch> <age> <number> -> "fresh" when the entry was stamped again
  sd="$tmp/ttl-state-$1-$2-$3" && mkdir "$sd" && then=$(( $(date +%s) - $2 )) &&
    echo "acme/ttl $1 $then $3 $3" > "$sd/pr-cache" || exit 1
  state_dir="$sd" pr_cache="$sd/pr-cache" sh -c '. "$1"; pr_fetch() { :; }; pr_entry acme/ttl "$2" "$3"' sh "$tmp/pr_entry.sh" "$1" "$tmp/ttl" || exit 1
  [ "$(awk '{ print $3 }' "$sd/pr-cache")" = "$then" ] && echo kept || echo fresh
}
check pr-ttl "$(ttl feat 200 -) $(ttl feat 280 7) $(ttl feat 400 -) $(ttl main 400 7)" 'kept kept fresh fresh'
# pr-hook.sh: gh pr create / glab mr create put the number from the printed URL into the cache; the
# branch is the one the command names, else the cwd branch when its origin is the repo of the URL
hc="$tmp/hook-config"
git init -q -b feat "$tmp/hooked" && git -C "$tmp/hooked" remote add origin git@github.com:acme/hooked.git || exit 1
hook() { # <command> <stdout> [cwd]
  jq -nc --arg c "$1" --arg o "$2" --arg d "${3:-$tmp}" \
    '{tool_name: "Bash", tool_input: {command: $c}, tool_response: {stdout: $o, stderr: ""}, cwd: $d}' |
    CLAUDE_CONFIG_DIR="$hc" sh ../scripts/pr-hook.sh
}
hook 'gh pr create -R acme/app --draft --head dev --title x' 'https://github.com/acme/app/pull/12'
hook 'gh pr create --fill' 'https://github.com/acme/hooked/pull/13' "$tmp/hooked"
hook 'gh pr create --fill' 'https://github.com/acme/other/pull/14' "$tmp/hooked"
hook 'gh pr view 15' 'https://github.com/acme/app/pull/15'
hook 'glab mr create -s feat3 --title x' 'https://gitlab.example.com/grp/sub/proj/-/merge_requests/9'
check pr-hook "$(awk '{ print $1, $2, $4, $5 }' "$hc/cc-stln/state/pr-cache" | tr '\n' ',')" \
  'acme/app dev 12 draft,acme/hooked feat 13 pending,gl:gitlab.example.com/grp/sub/proj feat3 9 pending,'
# any other command that prints a PR or MR URL (a script, an API call with escaped JSON slashes,
# gh pr view above) marks every entry of that repo as due for a check; other repos keep their stamp
hook 'glab mr create -s feat4 --title y' 'https://gitlab.example.com/grp/other/-/merge_requests/2'
hook 'python3 /tmp/mr.py' '7 opened draft https://gitlab.example.com/grp/sub/proj/-/merge_requests/7'
hook 'curl -X POST https://api.github.com/repos/acme/hooked/pulls' '{"html_url":"https:\/\/github.com\/acme\/hooked\/pull\/16"}'
due=$(( $(date +%s) - 300 ))
check pr-hook-due "$(awk -v d="$due" '{ print $1, $4, ($3 < d ? "due" : "kept") }' "$hc/cc-stln/state/pr-cache" | tr '\n' ',')" \
  'acme/app 12 due,acme/hooked 13 due,gl:gitlab.example.com/grp/sub/proj 9 due,gl:gitlab.example.com/grp/other 2 kept,'
exit $fail
