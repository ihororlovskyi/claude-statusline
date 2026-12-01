#!/bin/sh
# Fails when the checkout changes or removes a line of an ADR that is `accepted` in <base>
# (default origin/main), other than its Status line: an accepted record keeps its text, and a
# changed decision is a new record (docs/adr-adoption/policy.md). Added lines pass, so a link to
# the replacement can be added. Usage: sh tests/adr-check.sh [<base>]
set -eu
base=${1:-origin/main}
cd "$(dirname "$0")/.."
# a branch behind <base> is compared with the commit it started from; a shallow CI checkout has
# no merge base, and there HEAD is the merge of the PR into <base>
mb=$(git merge-base "$base" HEAD 2> /dev/null) && base=$mb
bad=0
for f in $(git ls-tree -r --name-only "$base" -- docs/adr); do
  case $f in *.md) ;; *) continue ;; esac
  git show "$base:$f" | grep -q '^Status: accepted' || continue
  lost=$(git diff --no-renames --unified=0 "$base" -- "$f" | sed -n '/^@@/,$p' | grep '^-' | grep -v '^-Status:' || true)
  if [ -n "$lost" ]; then
    echo "FAIL    $f is accepted: its text does not change, record a new ADR instead"
    echo "$lost"
    bad=1
  fi
done
[ "$bad" -eq 0 ] && echo "ok      accepted ADRs keep their text"
exit "$bad"
