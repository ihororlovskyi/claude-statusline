# Ship the usage fetcher with the status line

Status: accepted
Recorded date: 2026-12-01

Context: the `used:` line of Enterprise/Team accounts reads `~/.claude/usage-cache.json`.
Until v0.0.19 the cache was written by a private `~/.claude/usage-fetch.js` that every user
kept on their own. On 2026-11-13 its host, `claude.ai`, began answering 403 with a
Cloudflare page; the script swallowed the error, the status line dropped a cache older than
a day, and the line was gone for 17 days before anyone noticed. A teammate with an old copy
would hit the same, and a fix made on one machine reaches nobody else.

Decision: `scripts/usage-fetch.sh` is part of the repository and `install.sh` installs it
next to `statusline.sh`. On macOS it reads the Claude Code OAuth token from the login
keychain and asks `api.anthropic.com/api/oauth/usage`. The token goes to `curl` on stdin,
only the `spend` part of the answer (and, since December 2026, the model-scoped weekly limits: `display_name`, `percent`, `resets_at`) is cached, and every attempt records its time and
result in `statusline-state/usage-fetch`.

Reason: one maintained copy means an endpoint change is fixed once and ships with the next
release, and the recorded result plus the gray stale line make a failure visible. The
accepted trade-off: an installed script now reads a credential and calls an endpoint that is
not a documented API, on every machine that installs the status line, and it can break
again the way it did on 2026-11-13.

Alternatives:

1. Keep the fetcher private and only document a sample in the README: no credential access
   in the installed files, but every copy drifts and breaks alone.
2. Keep it in Node, as the private script was: `node` is not in the PATH of every shell
   that renders the status line, and `curl` and `jq` are already required.
3. Read the token for a custom `CLAUDE_CONFIG_DIR` too: its keychain entry has a suffix the
   script cannot derive, and the default entry may belong to another account. Left out.

Approval: the repository owner (ihororlovskyi) approved this decision on 2026-12-01, in the
Claude Code session that implemented the request
`20261201-0059-claude-statusline-used-line-protection`, answering the direct question about
this record after the merged script had run on an Enterprise account the same day (result
`ok`). The approval is also noted in the status line of that request in the
`skl-x-aiassist` workspace.
