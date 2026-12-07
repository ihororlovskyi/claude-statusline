#!/bin/sh
# Moves an install from before v0.0.29, when the files lived in the config dir itself, into
# cc-stln/: the caches move (the new place wins when it already has them), the old scripts, their
# backups and the version file go. install.sh runs it after writing cc-stln/; a rerun finds nothing.
set -u
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
DEST="$CLAUDE_DIR/cc-stln"
gray="" green="" reset=""
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  gray=$(printf '\033[90m') green=$(printf '\033[32m') reset=$(printf '\033[0m')
fi
say() { echo "$gray$* · $reset${green}success$reset"; }

move() {
  [ -e "$CLAUDE_DIR/$1" ] || return 0
  if [ -e "$DEST/$2" ]; then
    rm -rf "${CLAUDE_DIR:?}/$1" && say "$CLAUDE_DIR/$1 removed"
  else
    mv "$CLAUDE_DIR/$1" "$DEST/$2" && say "$CLAUDE_DIR/$1 moved to $DEST/$2"
  fi
}
move statusline-state state
move usage-cache.json usage-cache.json

# names of v0.0.1-v0.0.28 and of the unreleased cc-stln.sh layout; usage-fetch.js came before usage-fetch.sh
for f in statusline.sh subagent-statusline.sh usage-fetch.sh usage-fetch.js cc-stln.sh cc-stln-subagent.sh statusline-version; do
  for p in "$CLAUDE_DIR/$f" "$CLAUDE_DIR/$f.bak"; do
    [ -e "$p" ] || continue
    rm -f "$p" && say "$p removed"
  done
done
