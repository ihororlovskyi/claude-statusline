# Run the usage fetcher on every account

Status: accepted
Recorded date: 2026-12-01

Context: ADR 0001 shipped `scripts/usage-fetch.sh` for the `used:` line of Enterprise/Team
accounts, and the status line started it only where that line is drawn. In v0.0.22 the owner
asked for a usage line per model-scoped weekly limit under `week` (`fable:`). The status
line payload of Claude Code carries only the 5-hour and the 7-day window; the model-scoped
limits come from the same OAuth usage endpoint the fetcher already asks (`limits[]` with
`kind: weekly_scoped`).

Decision: the status line starts the fetcher on every account, Pro/Max included. Next to
`spend` the cache keeps, for each model-scoped weekly limit, `display_name`, `percent` and
`resets_at`, and nothing else of the answer. One attempt per 15 minutes, failed ones too
(5 minutes through v0.0.22).

Reason: the model lines have no other source, and one fetcher with one cache is simpler to
keep working than a second script. The accepted trade-off: the keychain token is now read,
and the undocumented endpoint asked, on every machine with the status line and for every
account type, where ADR 0001 covered only accounts with a `used:` line; a change of the
endpoint now breaks the model lines too. The 15-minute interval keeps the request count low
at the price of a line that can lag by that much.

Alternatives:

1. Start the fetcher on Pro/Max only behind a switch in the settings: no token read by
   default, but the `fable:` line would be off for everyone who did not find the switch,
   and no option existed for it before.
2. Fetch only on request (a command the user runs): no background requests, but the line
   would be stale most of the time.
3. Leave the model lines out until the payload carries them: no extra access, and no line.

Relation: extends ADR 0001, which stays accepted as written. Commit `f7a5586` (#61) had
added a clause about the model limits to its decision text; this record restores that text
and carries the change instead.

Approval: the repository owner (ihororlovskyi) approved this decision on 2026-12-01 in the
Claude Code session that released v0.0.22-v0.0.24, answering "приймаю" to the direct
proposal of this record (scope, trade-off and alternatives as above).
