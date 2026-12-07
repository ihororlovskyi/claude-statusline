#!/bin/sh
# Installs scripts/statusline.sh as cc-stln.sh, scripts/subagent-statusline.sh as subagent.sh, usage-fetch.sh,
# migrations.sh and pr-hook.sh into ~/.claude/cc-stln, writes the installed version there, wires statusLine and subagentStatusLine in
# settings.json with a PostToolUse hook (pr-hook.sh) and runs migrations.sh, which moves an older install from
# ~/.claude itself into cc-stln/;
# turns off the footer PR badge in ~/.claude.json, as line 1 of the status line shows the PR.
set -eu

REPO="ihororlovskyi/claude-statusline"
BRANCH="${CLAUDE_STATUSLINE_BRANCH:-main}"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
SETTINGS="$CLAUDE_DIR/settings.json"
# every file of cc-stln lives here; settings.json and .claude.json belong to Claude Code
DEST="$CLAUDE_DIR/cc-stln"
# <file in scripts/>:<installed name>
FILES="statusline.sh:cc-stln.sh subagent-statusline.sh:subagent.sh usage-fetch.sh:usage-fetch.sh migrations.sh:migrations.sh pr-hook.sh:pr-hook.sh"

# every step is a gray line ending in a green "success", the version line too, with a cyan name
# and version, then a hint with /restart in the lavender Claude Code gives slash commands (256-color
# 147: Terminal.app has no 24-bit color) on a terminal (NO_COLOR turns it off); logs and CI get plain text
gray="" cyan="" green="" reset="" cmd="" cmd_end=""
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  gray=$(printf '\033[90m') cyan=$(printf '\033[36m') green=$(printf '\033[32m') reset=$(printf '\033[0m')
  cmd=$(printf '\033[38;5;147m') cmd_end="$reset$gray"
fi
say() { echo "$gray$* · $reset${green}success$reset"; }

command -v jq > /dev/null 2>&1 || { echo "error: jq is required (brew install jq)" >&2; exit 1; }

mkdir -p "$CLAUDE_DIR"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# local clone: `sh install.sh` copies files from scripts/; piped from curl: download
repo_dir=$(cd "$(dirname "$0")" 2> /dev/null && pwd || echo "")
clone=""
if [ -n "$repo_dir" ] && [ -f "$repo_dir/install.sh" ] && [ -f "$repo_dir/scripts/statusline.sh" ]; then
  clone=1
  for p in $FILES; do cp "$repo_dir/scripts/${p%%:*}" "$tmp/${p#*:}"; done
  # the tag, or how far the clone is past it (v0.0.10-2-gabc1234-dirty)
  version=$(git -C "$repo_dir" describe --tags --always --dirty 2> /dev/null || echo "local clone")
else
  # the release asset has its tag here, a raw install.sh the branch it came from
  version=$BRANCH
  for p in $FILES; do
    curl -fsSL "https://raw.githubusercontent.com/$REPO/$BRANCH/scripts/${p%%:*}" -o "$tmp/${p#*:}"
  done
fi

[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
# custom dirs are single-quoted so spaces and shell metacharacters survive in the command
dir_ref="'$(printf '%s' "$CLAUDE_DIR" | sed "s/'/'\\\\''/g")'"
[ "$CLAUDE_DIR" = "$HOME/.claude" ] && dir_ref="~/.claude"
# built before any file is written, so an invalid settings.json stops the install with nothing changed;
# refreshInterval re-renders an idle status line, so the session times keep moving; a value already set is kept
# subagentStatusLine is back in Claude Code 2.1.339 (removed in 2.1.323), marked deprecated in favor of mods;
# a value of the user's own (not a cc-stln script) is kept;
# a PostToolUse hook on Bash puts a PR opened by gh pr create / glab mr create into the PR cache at once:
# our entry is taken out of any hook group and added again last, so a rerun changes nothing and the
# user's own hooks stay
jq --arg main "bash $dir_ref/cc-stln/cc-stln.sh" --arg sub "bash $dir_ref/cc-stln/subagent.sh" \
  --arg hook "bash $dir_ref/cc-stln/pr-hook.sh" \
  '.statusLine = {type: "command", command: $main, refreshInterval: (.statusLine.refreshInterval // 60)}
   | if (.subagentStatusLine == null) or (.subagentStatusLine.command // "" | tostring | test("subagent-statusline\\.sh|cc-stln"))
     then .subagentStatusLine = {type: "command", command: $sub} else . end
   | .hooks.PostToolUse = ([(.hooks.PostToolUse // [])[]
       | if (.hooks | type) == "array"
         then .hooks |= map(select((.command // "" | tostring | test("cc-stln/pr-hook\\.sh")) | not))
         else . end
       | select((.hooks | type) != "array" or (.hooks | length) > 0)]
     + [{matcher: "Bash", hooks: [{type: "command", command: $hook}]}])' \
  "$SETTINGS" > "$tmp/settings.json" ||
  { echo "error: $SETTINGS is not valid JSON, nothing was changed" >&2; exit 1; }

mkdir -p "$DEST"
for p in $FILES; do
  f=${p#*:}
  target="$DEST/$f"
  if [ -f "$target" ] && ! cmp -s "$tmp/$f" "$target"; then
    cp "$target" "$target.bak"
    say "$target backed up to $target.bak"
  fi
  cp "$tmp/$f" "$target"
  chmod +x "$target"
  say "$target installed"
done

# the backup is made only when the file changes, so a rerun keeps the one from before the install
if cmp -s "$tmp/settings.json" "$SETTINGS"; then
  say "$SETTINGS is already set up"
else
  cp "$SETTINGS" "$SETTINGS.bak"
  mv "$tmp/settings.json" "$SETTINGS"
  say "$SETTINGS updated (backup: $SETTINGS.bak)"
fi

# global config: ~/.claude.json, or .claude.json inside CLAUDE_CONFIG_DIR when it is set;
# Claude Code owns the file, so a missing one is not created and only this key is changed
GLOBAL="${CLAUDE_CONFIG_DIR:+$CLAUDE_CONFIG_DIR/.claude.json}"
GLOBAL="${GLOBAL:-$HOME/.claude.json}"
if [ ! -f "$GLOBAL" ]; then
  echo "warning: $GLOBAL not found - start Claude Code once and rerun, or set \"prStatusFooterEnabled\": false there by hand" >&2
elif ! jq -e '.prStatusFooterEnabled == false' "$GLOBAL" > /dev/null 2>&1; then
  cp "$GLOBAL" "$GLOBAL.bak"
  jq '.prStatusFooterEnabled = false' "$GLOBAL" > "$tmp/claude.json"
  mv "$tmp/claude.json" "$GLOBAL"
  say "$GLOBAL prStatusFooterEnabled disabled (backup: $GLOBAL.bak)"
else
  say "$GLOBAL prStatusFooterEnabled is already disabled"
fi
is_release() { printf '%s' "$1" | grep -Eq '^v?[0-9]+(\.[0-9]+)*$'; }
# on a terminal a release version is drawn small (v0.0.22 as ᵛ⁰·⁰·²²); anything else (a branch, a
# describe of a clone) stays as it is
small() {
  if [ -n "$cyan" ] && is_release "$1"; then
    printf '%s' "$1" | sed -e 's/^v/ᵛ/' -e 's/0/⁰/g' -e 's/1/¹/g' -e 's/2/²/g' -e 's/3/³/g' -e 's/4/⁴/g' \
      -e 's/5/⁵/g' -e 's/6/⁶/g' -e 's/7/⁷/g' -e 's/8/⁸/g' -e 's/9/⁹/g' -e 's/\./·/g'
  else
    printf '%s' "$1"
  fi
}
# a branch or a clone past its tag shows the latest tag and what it came from: main as
# "v0.0.27 (main)", any other branch or a clone describe as "v0.0.27 ➔ cc-stln v0.0.28 (<branch>)", the patch
# after it being the release it would become. The latest tag comes from the clone's own tags, else the
# redirect of releases/latest; when it is unknown, the version shows as it is
shown=$(small "$version") rel=""
if ! is_release "$version"; then
  if [ -n "$clone" ]; then
    latest=$(git -C "$repo_dir" describe --tags --abbrev=0 2> /dev/null || true)
  else
    latest=$(curl -fsSI "https://github.com/$REPO/releases/latest" 2> /dev/null |
      sed -n 's#^[Ll]ocation: .*/tag/\([^/[:space:]]*\)[[:space:]]*$#\1#p' | head -n 1)
  fi
  if printf '%s' "$latest" | grep -Eq '^v[0-9]+(\.[0-9]+)+$'; then
    if [ "$version" = main ]; then
      shown="$(small "$latest") (main)" rel=$latest
    else
      # the next patch is not tagged yet: a release candidate, "rc-" first, v kept as in tags (small "ʳᶜ " on a
      # terminal), as the status line corner draws it
      rc="rc-"
      [ -n "$cyan" ] && rc="ʳᶜ "
      next=$(printf '%s' "$latest" | awk -F. -v OFS=. '{ $NF = $NF + 1; print }')
      shown="$(small "$latest")$reset$gray ➔ $reset${cyan}cc-stln $rc$(small "$next") ($version)" rel="$latest $next"
    fi
  fi
fi
# the status line draws the first line on its last line, and the second (latest tag, next release)
# in its place when there is one; no output line for it (the release checklist compares the plain
# output word for word); scripts/statusline.sh stays the same file as the installed cc-stln.sh
{ printf '%s\n' "$version"; [ -z "$rel" ] || printf '%s\n' "$rel"; } > "$tmp/statusline-version"
cp "$tmp/statusline-version" "$DEST/version"
sh "$DEST/migrations.sh"
echo "${cyan}cc-stln $shown$reset$gray installed · $reset${green}success$reset"
echo "${gray}use $cmd/restart$cmd_end in active claude-code session to pick up the updated statusline$reset"
