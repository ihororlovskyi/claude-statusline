# cc-stln (Claude Code Statusline)

Custom status line for [Claude Code](https://code.claude.com): `scripts/statusline.sh` renders the main status line, `scripts/subagent-statusline.sh` renders the per-agent rows in the agent panel (see "Agent panel" below). They are installed as `~/.claude/cc-stln/cc-stln.sh` and `~/.claude/cc-stln/subagent.sh`.

```
Opus 5.5 medium · thinking:on · 13 prompts  1·4·8
➜  my-project git:(main) ✗ · PR #11 ready
↳  acme/skills git:(dev) ✗ · PR #109 merged
       skills: ~3,087 tok ~0.3%  memory: ~9,812 tok ~1.0%
      session started 09:40  going 3h 12m  cache 2m 41s
      session:░░░░░░░░░░ 4%  40,213 tok /1M  +777 tok
       5hours:░░░░░░░░░░ 9%  Mon 19:00  0h 53m  $0.88  +$0.12
         week:████░░░░░░ 45%  Tue 21:10  1d 3h 3m  1h 13m  +5m 32s
        fable:███░░░░░░░ 34%  Sat 05:59  4d 8h 40m
      total 1,234,567 tok  +4,321 tok                cc-stln ᵛ⁰·⁰·²⁸

↳ rc-verifier  Opus 5.5 low  6,512 tok  $0.05  Running ping in foreground
↳ Explore  Haiku 5.5  12,104 tok  $0.01  explorer
```

## Install

```sh
curl -fsSL https://github.com/ihororlovskyi/claude-statusline/releases/latest/download/install.sh | sh
```

This installs the latest release.

From a local clone:

```sh
git clone https://github.com/ihororlovskyi/claude-statusline.git your-dir-name
cd your-dir-name
sh install.sh
# or, without cd
sh your-dir-name/install.sh
```

The installer:

- copies `scripts/statusline.sh` as `cc-stln.sh`, `scripts/subagent-statusline.sh` as `subagent.sh`, `scripts/usage-fetch.sh` (the monthly spend of the `used:` line, see below), `scripts/migrations.sh` and `scripts/pr-hook.sh` (the PR hook, see below) to `~/.claude/cc-stln/` (an existing different file is saved with a `.bak` suffix) and writes the installed version to `~/.claude/cc-stln/version`. Every file cc-stln writes lives in that folder too: `usage-cache.json` and the `state/` caches. Only `settings.json` and `.claude.json`, which belong to Claude Code, are changed outside it (shown on the last line of the status line, see below);
- sets `statusLine` and `subagentStatusLine` in `~/.claude/settings.json` (a `subagentStatusLine` that runs a script of your own is kept) (previous file saved as `settings.json.bak` when it changes, so a rerun keeps the original; an invalid file stops the installer before anything is written):

```json
"statusLine": {
  "type": "command",
  "command": "bash ~/.claude/cc-stln/cc-stln.sh",
  "refreshInterval": 60
},
"subagentStatusLine": {
  "type": "command",
  "command": "bash ~/.claude/cc-stln/subagent.sh"
}
```

Claude Code 2.1.323 removed `subagentStatusLine`; 2.1.339 has it again, marked "deprecated in favor of mods and will stop working in a future release" (its binary, December 2026; not yet checked live that the panel calls the script). Through v0.0.28 the files lived in `~/.claude/` itself (`statusline.sh`, `subagent-statusline.sh` until v0.0.18, `usage-fetch.sh`, `statusline-version`, `usage-cache.json`, `statusline-state/`). The installer then runs `cc-stln/migrations.sh`: it moves `usage-cache.json` and `statusline-state/` into `cc-stln/` (`state/`) and removes the old scripts, their `.bak` copies and `statusline-version`, a `· success` line each, but only a file whose text shows it came from cc-stln: your own `statusline.sh`, or the `statusline.sh.bak` an older installer kept of it, stays (`kept: not a cc-stln file`); a rerun finds nothing.

- adds a `PostToolUse` hook on `Bash` (`bash ~/.claude/cc-stln/pr-hook.sh`) to `hooks` in `settings.json`: after `gh pr create` or `glab mr create` it takes the number from the URL the command printed and writes it into the PR cache, so the new PR shows at once instead of after the next check. The branch is the one the command names (`--head`/`-H`, `--source-branch`/`-s`), else the branch of the session folder when its `origin` is the repo of the URL; the state is `draft` with `--draft`, else `ready` until the next check. Any other command that prints a PR or MR URL (an MR opened through the GitLab API by `curl` or a script, `gh pr view`) makes the next render check that repo's PRs again instead of waiting for the 5-minute recheck. Your own hooks stay; a rerun keeps one entry. Not verified live yet.

- turns off the PR badge in the prompt footer, as the status line shows the PR itself: sets `"prStatusFooterEnabled": false` in `~/.claude.json` (`$CLAUDE_CONFIG_DIR/.claude.json` when it is set; previous file saved as `.claude.json.bak`, other keys are kept). A missing file is not created, the installer only warns. To bring the badge back, turn on **Show PR status footer** in `/config`.

Every step prints a line ending in `· success` (`~/.claude/cc-stln/cc-stln.sh installed · success`, `~/.claude.json prStatusFooterEnabled is already disabled · success`). The version line names what was installed: `cc-stln v0.0.11 installed · success` for a release. An install from `main` shows the latest tag and the branch (`cc-stln v0.0.11 (main)`); any other branch, or a clone past its tag, the latest tag, the release it would become (the next patch, not tagged yet, so marked `rc-`) and what it came from (`cc-stln v0.0.11 ➔ cc-stln rc-v0.0.12 (my-branch)`, a clone: `(v0.0.11-2-gabc1234-dirty)`). When the latest tag cannot be read (no network, a clone without tags), the branch or `git describe` shows alone. The last line is `use /restart in active claude-code session to pick up the updated statusline`. On a terminal the output is gray, `success` green, the name and version cyan (the `➔` gray), release versions drawn small (`cc-stln ᵛ⁰·⁰·¹¹ ➔ cc-stln ʳᶜ ᵛ⁰·⁰·¹²`, as the status line corner draws it), and `/restart` lavender, as Claude Code draws a slash command; piped output and `NO_COLOR` get plain text. v0.0.28 printed `Done - cc-stln ... installed, `/restart` Claude Code to pick up the status line`; until v0.0.27 the line named `claude-statusline` and said `restart Claude Code`.

Restart Claude Code afterwards. `CLAUDE_CONFIG_DIR` is respected.

Requirements: `jq`, `curl`, `awk` (macOS defaults are fine); `gh` (logged in) for PR numbers of repos other than the current one; `glab` (logged in to the host, or `GITLAB_TOKEN`) for merge requests on GitLab.

## What it shows

**Main status line**

- the first line: model and effort level (omitted for models without effort), a gray dot and the thinking mode (`thinking:on` / `off`, `no` when unknown); without a model name only the thinking mode is shown, and with no context data the session cost ends this line;
- second line: directory (the repo root inside a git repo, so a `cd` into a subfolder keeps the repo name; a worktree shows its own folder; an OSC 8 hyperlink to the repo page when `origin` is on GitHub or GitLab), git branch with dirty marker, the pull request of the branch (`· PR #11 ready`; `MR` for a GitLab merge request), the whole `PR #11 ready` an OSC 8 hyperlink to the pull request (Cmd+click in a terminal that supports them, such as iTerm2, Kitty or WezTerm);
- one `↳` line per other git repo the session edited (`Edit`, `Write` and `NotebookEdit` calls of the session and its agents, and from shell commands `git -C <dir>` with a writing subcommand (`commit`, `add`, `push`, `checkout`, ...); a command is taken part by part (split at `;`, `&&`, `||`, `|` and new lines, a heredoc staying with its part): a part that writes (`sed -i`, `mv`, `python`, ...) adds every literal `/` or `~/` path in it, heredoc included, and in the script it runs (`python3 <file>`), but not the script itself, a part that only redirects adds the redirect target, and a command with such a part adds `cd <dir>`; a path in a shell variable, as in a loop, or built in code is not seen, and a repo the writing part only reads still counts; the path of the part's own command, an interpreter such as `/opt/homebrew/bin/python3` (also after `env [-u X]` and `VAR=value` assignments), and the values of those assignments are no edits). A repo that only shell commands named gets its line only when it shows a trace of change since the session started: a dirty working tree, a reflog entry of any ref (commit, checkout, merge, reset, pull) or a `FETCH_HEAD` (a fetch or pull) newer than the session start; one an `Edit`, `Write` or `NotebookEdit` named is always shown. Each line shows `owner/repo` of its GitHub `origin` (the owner is dropped when it matches the current repo's, the folder name without a GitHub remote; the name links to the repo page, as on the second line), branch (a short hash on a detached HEAD), dirty marker and PR. A linked git worktree gets its folder name after the name (`acme/lib wt:lib-fix git:(fix)`), so it differs from the main checkout of the same repo. The line of a linked worktree is hidden once the pull request (or GitLab merge request) of its branch is merged, unless the worktree still has uncommitted changes; a worktree whose folder is gone has no line either. A path through a symlink counts as the repo it points to;
- `PR`, the number and one state word: `draft`, `ready` (open for review), `merged` or `closed` (closed unmerged), all in one color that follows the footer badge: yellow waiting for review, green approved, red changes requested (all three `ready`), gray `draft` and `closed`, magenta `merged`. The current repo's PR comes from Claude Code (the same data as the footer badge); otherwise, and for the other repos, from `gh pr list` with the first logged-in `gh` account that can read the repo (`GH_ACC` from the repo's `.env/.env` first, then the active account), run in the background at most every 5 minutes per branch; a PR opened by `gh pr create` or `glab mr create` inside Claude Code shows on the next render through the `PostToolUse` hook (`cc-stln/pr-hook.sh`), and one whose URL another command printed (an API call, a script) shortly after, once the check it triggers answers. A repo whose `origin` is not GitHub (GitLab, self-hosted too: the host comes from the remote URL) asks `glab api --hostname <host>` the same way and shows `· MR !9` (a link to the merge request, same state colors), or a gray `· no MR` when the branch is pushed (a `refs/remotes/origin/<branch>` exists, not the default branch) and has no merge request; without `glab`, access or an answer nothing is shown. A `GITLAB_TOKEN` from the environment is used only for `gitlab.com` and `GITLAB_HOST`; any other host gets only what `glab` keeps for it (keyring or config), as the host name comes from the remote URL;
- an estimate of the context taken by the skill listing (`skills: ~3,087 tok ~0.3%`, share of the context window): `name` + `description` from `SKILL.md` frontmatter in the project `.claude/skills/` and `~/.claude/skills/`, counted per skill as `skl-x` does (3 characters per token, rounded per skill), so the number equals the `skl-x ls` total for the same skills (an emoji counts one character here and two in `skl-x`); plugin skills and skills with `disable-model-invocation: true` are not counted. The first label of that line (`skills:`, or `memory:` when there are no skills) is right-aligned to the bar labels, so its colon stands in their column; with no bar lines it stays at the left edge;
- after it, the same estimate for memory files, the instructions Claude Code loads into every turn (`memory: ~22,600 tok ~2.3%`, the "Memory files" of `/context`): `CLAUDE.md`, `.claude/CLAUDE.md` and `CLAUDE.local.md` in the project dir and every dir above it (`AGENTS.md` and `.claude/AGENTS.md` instead when there is none of them, unless the built-in `agents-md` plugin is off), `~/.claude/CLAUDE.md`, the managed `CLAUDE.md`, rules in the project `.claude/rules/` and `~/.claude/rules/` without `paths:` frontmatter, `@path` imports of all of these up to four hops deep (not inside code spans, code blocks or HTML comments; a missing file is skipped, each file counts once), and the first 200 lines (at most 25,000 bytes) of the auto memory `MEMORY.md` when `autoMemoryEnabled` is on. Whole files are counted at about 3 bytes per token, minus block-level HTML comments and rule frontmatter, which Claude Code strips. In November 2026 it was within 1% of `/context` on a 68 KB setup (Ukrainian and English text). Not counted: `CLAUDE.md` files of subdirectories and path-scoped rules, which load on demand, `claudeMdExcludes`, `--add-dir` dirs, and the `claude-md-and-agents-md` and `managed-only` modes of **Project instructions**; external imports count as approved. The total is cached in `~/.claude/cc-stln/state/` and recounted when one of the files changes or a new one appears;
- context window usage bar with tokens used / window size, then how much the context has grown since the current prompt started (`+777 tok`, same color as the token count; hidden when it has not grown, on the first render of a session and when the payload has no `session_id`). The prompt boundary comes from the session transcript; per-session state lives in `~/.claude/cc-stln/state/` and files idle for 7 days are removed;
- at the end of the first line after the thinking mode (` · 13 prompts  1·4·8`), the number of prompts in the session (`13 prompts`), and after a compaction the prompts before each one and since the last (`1·4·8`, newest first: 1 since the last compaction, 4 before it, 8 before the one before; the total and the count since the last compaction are white, a `0` right after a compaction stays gray). Counted from user entries in the session transcript: tool results, slash-command and `!` shell entries, agent notifications and `/compact` itself are not prompts, so a prompt that starts with `<` or `/compact` is not counted either. After `/rewind` only the prompts of the active branch count (`0 prompts` when it went back to the start), and the agent time below drops the turns of the dropped branch too;
- 5-hour session and 7-day weekly rate limit bars with the reset moment in local time and time to reset. The first payload after `/restart` has no rate limits until Claude Code gets an API response, so the last ones seen are saved in `~/.claude/cc-stln/state/rate-limits` (one file for the account) and shown meanwhile with a gray percentage; a cached window whose reset has passed shows an empty bar and `--%` without a reset time. The session cost sits on the `5hours` line (with no rate limits, on the `used` line, or on the `session` line when there is no `used` line), followed by the cost of the current prompt so far (`+$0.12`, from the same per-session state as `+777 tok`; hidden below one cent and on the first prompt of a session, where it would repeat the session cost);
- on a subscription, one line per model-scoped weekly limit under `week` (`fable:███░░░░░░░ 34%  Sat 05:59  4d 8h 40m`, the label is the model name in lower case), with the bar, colors, reset moment and time to reset of the `week` line. The status line payload has no such window, so it comes from `~/.claude/cc-stln/usage-cache.json` (the same cache and fetcher as the `used` line, see below, macOS only): no cache or no such limit, no line. A cache older than 24 hours is drawn with a gray percentage and `3d old` at the end; a limit whose reset has passed shows an empty bar and `--%`. A name that is not 1 to 12 characters of `a-z0-9 ._-` after lower-casing is skipped;
- at the end of the `week` line (on Enterprise/Team `rest`; the model lines under `week` do not take it): the time the agent has worked in the session in white (the `turn_duration` entries Claude Code writes when a turn ends, plus a turn still running), then `+` the time of the current or last prompt in gray (`1h 13m  +5m 32s`);
- right under the `skills:`/`memory:` line, when the session started in local time (its first transcript entry; with the day name once it is a day old) and how long it has been going and the age of the prompt cache (`session started 09:40  going 3h 12m  cache 2m 41s`); the last line holds the total tokens of the session (`total 1,234,567 tok  +4,321 tok`), with the version on its right (all on the last line through v0.0.29). The age is the time since the last API response (the last assistant entry of the transcript; a long turn with tools refreshes it on every step), and its color tells whether the next prompt still reads the context from the cache or writes it again at full price: green under 5 minutes (alive with either cache TTL), yellow from 5 minutes to 1 hour (alive only with the 1-hour TTL, which Claude Code uses almost always), red from 1 hour (expired). When the last response wrote the cache with the 5-minute TTL only, the age turns red from 5 minutes, with no yellow zone. Nothing is shown before the first response. The installer sets `refreshInterval: 60` (a value already set is kept), so the times move while the session is idle; between renders the age and its color can lag by up to a minute. The total is `input + output + cache creation + cache read` tokens of every response, counted once each (a response written as several transcript records is not repeated), summed over the main transcript and the subagent ones next to it (`<session>/subagents/agent-*.jsonl`), so it includes subagent work and keeps growing across `/compact`. The payload has no such field, so the transcripts are read incrementally: the byte offset and the running sum are cached in `~/.claude/cc-stln/state/tok-*`, and a transcript that shrank or was replaced is read again. Like `+777 tok` on the `session` line, `+4,321 tok` after it is the growth since the current prompt started (the total when it started is kept per transcript); it is white, hidden at zero, on the first render with no state and after a replaced transcript. Nothing is shown before the first response, while a very large transcript (over 8 MB per render) is still being caught up, or when the counts cannot be read;
- the installed version at the right edge of the last line the status line prints (`cc-stln ᵛ⁰·⁰·²⁴`, the short name, cyan, a release drawn small as the installer does, its `v` as small `ᵛ`; a branch or a clone past its tag as the release it would become after an `rc` mark, `cc-stln ʳᶜ ᵛ⁰·⁰·²⁵` (`ʳᶜ⁻⁰·⁰·²⁵` in v0.0.29), or the latest tag alone for `main`; any other version, such as a branch the installer could not find a tag for, as it is). The installer writes it to `~/.claude/cc-stln/version` (`$CLAUDE_CONFIG_DIR/cc-stln/version`), the same text its last line prints; a missing, empty or invalid file (more than 60 characters, or any other than `A-Za-z0-9._-`) shows no version. The right edge is four columns short of the terminal width, which Claude Code gives the script as `COLUMNS` (its docs ask for a line at least that much narrower); a line too long for the version to fit with two spaces before it shows none, and without `COLUMNS` (older versions) the version follows the line after two spaces. The alignment is not checked in a live Claude Code;

Bars turn yellow at 50% and red at 80%. Token counts turn yellow at 100,000 and red at 150,000 tokens.

**Enterprise / Team accounts**

Usage-based plans have no 5-hour and 7-day limits, so Claude Code sends no `rate_limits` and the `5hours` / `week` bars are not shown (unless rate limits were saved earlier from a subscription in the same config dir: that cache is removed after 7 days without changes). Instead the last line shows how much of the billing month has passed and the time left until the reset (1st of the month, 00:00 UTC):

```
Opus 5.5 medium · thinking:on · 13 prompts  1·4·8
➜  my-project git:(main) ✗
       skills: ~3,087 tok ~0.3%  memory: ~9,812 tok ~1.0%
      session started 09:40  going 3h 12m  cache 2m 41s
      session:░░░░░░░░░░ 4%  40,213 tok /1M  +777 tok  $0.88  +$0.12
         rest:█░░░░░░░░░ 12%  27d 4h 24m  1h 13m  +5m 32s
      total 1,234,567 tok  +4,321 tok
```

The session cost (on the `used` line when it is shown, else on the `session` line) is still an API-price estimate from Claude Code, not your contract price.

On macOS a monthly spend bar is added above `rest`. The installed `~/.claude/cc-stln/usage-fetch.sh` refreshes `~/.claude/cc-stln/usage-cache.json` in the background, at most every 15 minutes: it reads the Claude Code OAuth token from the login keychain (`Claude Code-credentials`) and asks `api.anthropic.com/api/oauth/usage`, which is not a documented API. The token goes to `curl` on stdin and is never written anywhere; only the `spend` part of the answer and the model-scoped weekly limits (`display_name`, `percent`, `resets_at` of the `limits` entries of kind `weekly_scoped`) are cached. The fetcher also runs for Pro/Max accounts (every render with a cache older than 15 minutes or none starts it, throttled the same way) to fill the lines under `week`. Delete `~/.claude/cc-stln/usage-fetch.sh` to turn this off (`install.sh` puts it back).

```
      session started 09:40  going 3h 12m  cache 2m 41s
      session:░░░░░░░░░░ 4%  40,213 tok /1M  +777 tok
         used:████░░░░░░ 42%  $210.00/$500  $0.88  +$0.12
         rest:█░░░░░░░░░ 12%  27d 4h 24m  1h 13m  +5m 32s
      total 1,234,567 tok  +4,321 tok
```

A cache older than 24 hours is still drawn, with a gray percentage and its age (`used:██░░░░░░░░ 25%  $123.45/$500  3d old`): the fetcher has stopped working. `~/.claude/cc-stln/state/usage-fetch` holds the time and result of its last attempt (`ok`, `http-403`, `no-token`, `bad-response`, `curl-error`, `missing-tool`, `custom-config-dir`; `started` while an attempt runs). With a custom `CLAUDE_CONFIG_DIR` the fetcher does nothing: that account's keychain entry has another name. An older `~/.claude/usage-fetch.js` is removed by `migrations.sh`.

Cache shape: `{"timestamp": <ms>, "data": {"spend": {"used": {"amount_minor", "exponent"}, "limit": {"amount_minor", "exponent"}, "percent"}, "limits": [{"display_name", "percent", "resets_at"}]}}` (`limits` only when the response has model-scoped ones, `spend` only when it has a spend object; a response with a `limits` array and no such limit empties the cached ones); one without a valid `timestamp` or without a spend limit is not drawn.

**Agent panel** (`subagentStatusLine`, `scripts/subagent-statusline.sh`)

> **Note:** Claude Code 2.1.323 removed `subagentStatusLine`; 2.1.339 has it again, marked "deprecated in favor of mods and will stop working in a future release" (its binary, December 2026; not yet checked live that the panel calls the script). Claude Code 2.1.323-2.1.338 does not call the script and the panel shows the built-in format (`● main`, `○ general-purpose <description>  14s · ↓ 67.7k tokens`). The installer sets it up:

```json
"subagentStatusLine": {
  "type": "command",
  "command": "bash ~/.claude/cc-stln/subagent.sh"
}
```

One row per running agent: agent name, model, effort level, tokens used, estimated cost, current activity. Finished agents are hidden.

- The agent name comes from the `agent-<id>.meta.json` Claude Code writes next to the agent transcript. Named types (`rc-verifier`, `Explore`) show their type, which carries the role. `general-purpose` and `fork` agents show the task `description` the parent gave the Agent tool (`Re-review plan round R4`) instead, cut to 40 characters with `…`; without a description they show the type. Without the file the row starts with the model.

- Effort is the level the agent actually runs with, read from its transcript: the `effort` in the agent's `.claude/agents/*.md` frontmatter, otherwise the session's. Asking for an effort in the prompt text does not change it. Models without effort (Haiku) show none.

- Tokens use the same color thresholds as the `session` token count: yellow at 100,000, red at 150,000.
- Cost is not part of the Claude Code payload, so it is estimated from the agent transcript's `usage` and public [API pricing](https://platform.claude.com/docs/en/about-claude/pricing), including cache writes/reads, fast mode, and US-only inference. Update the price table in `scripts/subagent-statusline.sh` when pricing changes.

On Claude Code 2.1.322 and earlier, background shells are not passed to `subagentStatusLine`, so they cannot be shown as rows.

Have fun! ;)
