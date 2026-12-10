# AGENTS.md: guide for AI coding agents

This file is for AI agents working on this repo. Humans should start with README.md.

## What this is

A bash command-line tool. `bin/ai` shows a picker of coding-agent CLIs with plan usage, then starts the chosen one in the current folder. `bin/cla` and `bin/cla-team` are tiny scripts that call `bin/ai cla…`. They are not symlinks, because Git on Windows turns symlinks into text files. `bin/*.cmd` start the same scripts with Git Bash from PowerShell or CMD. There is no build step and no package manager.

**Hard requirement: nothing to install.** The tool must run on the bash built into macOS (3.2), Linux and WSL, and on Git Bash on Windows. fzf, jq and tmux are optional, and every feature that needs one must degrade gracefully when it is missing.

## Layout

| Path | Contents |
| --- | --- |
| `bin/ai` | Entry point. Finds the repo by following symlinks, sources `lib/` and `plugins/`, calls `ai_main`. |
| `lib/core.sh` | `ai_main` and its subcommands, the providers file, rows and bars, the picker (fzf or numbered menu), and launching (`_ai_exec`). |
| `lib/trust.sh` | Shared folder trust. One `_has` / `_add` pair per agent, listed in `AI_TRUST`. |
| `lib/failover.sh` | Failover: `ai failover` commands, priority screen, and `_fo_run` (relaunches the session on the next account after a limit). |
| `mods/failover/` | Claude Code mod. Its `classic.StopFailure` hook, on `rate_limit`, writes `$AI_FO_HANDOFF` and ends that claude. |
| `plugins/<name>.sh` | Usage rows or a custom launch for the provider named `<name>`. `claude.sh` also implements `cla` / `cla-team`. |
| `scripts/statusline-usage.sh` | Claude Code status line command that saves `rate_limits` to `$CLAUDE_CONFIG_DIR/usage/usage.json`. |
| `lib/plugins.sh` | User plugins: `ai plugin ls\|add\|new\|update\|setup\|rm\|on\|off\|do\|order\|owners`, picker rows, manifests, order and wrap activation. |
| `lib/wrap.sh`, `lib/shim/` | Shared session wrap implementation and PATH entries for claude/codex/gemini; embedded by the TUI. |
| `plugins-extra/` | Bundled plugins that `ai plugin add <name>` installs (`cliproxy/`). |
| `tui/` | Rust TUI (`ai-launcher`): `✻ home` tab listing accounts, each CLI in its own full-width tab, failover in place. |
| `.github/workflows/` | `ci.yml` (branches/PRs), `release.yml` (on merge to main: version from the PR's branch prefix, build all platforms, publish release + npm), `npm-publish.yml` (called by release). |
| `scripts/next-version.sh` | Release version from a branch prefix and the last tag (`major/` `breaking/`, `feature/`, `enhance/` `fix/`; others none). |
| `npm/` | npm package files: `ai-launcher`, one package with every platform's binary in `bin/<platform>-<arch>/`. |
| `scripts/npm-pack.sh` | Builds the npm packages from release binaries. |
| `tui/src/plugins.rs` | TUI side of plugins: same folder, protocol and `add` rules in Rust (bundled plugin embedded with `include_str!`). |
| `templates/plugin/` | Starter for `ai plugin new <name>` (`plugin`, `setup`, `about`, README). Copied, never run. |
| `tests/check.sh` | Self-check of every feature against a fake `$HOME`. |
| `tests/cliproxy.sh` | Self-check of the cliproxy plugin against a fake proxy. |
| `docs/screenshot.png`, `docs/tui.png`, `docs/tui-tab.png` | README images (bash picker, TUI home, TUI tab), rendered from demo data. |

## Contracts to keep

- **Picker row:** `<provider> TAB <id> TAB <shown text>`, printed with `_ai_row`. On selection, `ai` calls `_ai_<provider>_run <id> [args]` if it exists, otherwise `_ai_exec "<saved command>"`.
- **`_ai_choose` output:** `<action>\n<row>`, where action is empty (launch), `team`, `add`, `edit`, `delete`, `failover` or `order`. A third arg `keys` is the main picker, and `order` is the failover priority screen, whose actions are empty (back), `up`, `down`, `toggle`, `clear`, `failover` or `auto` (toggle `<$AI_FO_ORDER>.auto`). It returns non-zero on cancel. The fzf and menu versions must behave the same.
- **Trust flag:** shared trust is off unless the flag file `trust.on` exists beside the providers file (`ai trust on|off|status`).
- **Failover files:** order file `failover` next to the providers file (`$AI_FO_ORDER`, lines `member<TAB>on|off`), flag file `failover.on` beside it (failover is on only with the flag and jq), and state dir `$AI_FO_STATE` (`limited/<member>` marks by mtime, `handoff.<pid>.json`). Members are `claude/<account>` for each cla account, or the name of a provider that runs claude or codex. Not used in team mode. Both bash and the TUI share the flag file `<$AI_FO_ORDER>.auto` (`ai failover auto on|off`, TUI `s`): missing (default) means failover moves only after the user answers `y` (default No); present means it counts down (bash `AI_FO_WAIT`, default 5 s; TUI 5 s) and moves by itself, any key / Enter now, `q` stops. A move to a codex member shows the OpenAI warning on the card / notice, and follows `.auto` like any other member. The TUI also keeps `<$AI_FO_ORDER>.mode` (`wrr` or `failover`), `.weights` (`member<TAB>weight`), `.model` (one model name) and `$AI_FO_STATE/wrr` (`member<TAB>score`, smooth weighted round-robin state). These are TUI-only: bash must ignore them and must never break when they are present. Both bash and the TUI share `<$AI_FO_ORDER>.default` (one line: `claude/<account>`, a provider name, or `plugin:<name>/<id>`), the entry plain `ai` starts without the picker; an entry that no longer exists is ignored.
- **Plugin hooks:** `_ai_<name>_rows` (optional, prints rows, only called when jq exists) and `_ai_<name>_run <id> [args]` (optional). `<name>` matches a provider name in the providers file.
- **Plugins:** folder `${AI_PLUGINS:-<dir of providers file>/plugins}/<name>/` (name `[A-Za-z0-9_-]+`) with an executable `plugin` answering `rows`, `actions`, optional `menu`, `do <action>`, `launch <id> [args]` (line formats, 2 s / 2 s / 2 s / 30 s timeouts, a TUI's first `rows`/`actions` per plugin per session gets 10 s, `do` timeout overridable with `AI_PLUGIN_DO_TIMEOUT` for tests, no tty, env `AI_PLUGIN_DIR`, detail lines `  <TAB>text`: see README "Plugins"). `menu` (TUI only; bash ignores it) is tab-separated `tab<TAB>list|radio|checklist<TAB><title>[<TAB>order|weight]`, `item<TAB><id><TAB><label>[<TAB>on]`, `row<TAB><key><TAB><label><TAB>1|0<TAB><n|-><TAB><note><TAB><on-id><TAB><off-id><TAB><dec-id><TAB><inc-id>` (`-` = none); the `a` window runs only ids from the copy it opened with, a checklist's diff as `do` steps in the order: unplaced ticks (links), ticks, moves (dec-id per place risen), weights; a plugin without `menu` keeps the `actions` form (`tui/src/menu.rs`, README "Menu"). `<plugin>/.off` (empty) means off: never run, section shows `<name> · off`. `<plugin>/.source` is the git URL used by `update`. Optional `about` (first line, 60 chars, control chars dropped) is shown in `ai plugin ls`, the available list and the TUI Plugins screen. Optional `setup` must be a regular file (never a link); `add` stages the plugin in `<plugins>/.<name>.install` (never listed; removed on no, failure, or Ctrl-C), shows the whole script, and runs it only after approval: once, with a tty, in the plugin folder, `AI_PLUGIN_DIR` set, exit 0 = installed, and the reviewed copy is what runs. `ai plugin setup <name>` and TUI `s` re-run it (failure keeps the plugin); `update` never runs it. Setup must be safe to re-run and never overwrite user config. `ai plugin new <name>` copies `templates/plugin/`. `AI_YES=1` approves the bash review in tests only. TUI review: Plugins screen only, approve ignored for 0.7 s, invisible chars as `<U+XXXX>`, closed setup tab = failure. `lib/plugins.sh` and `tui/src/plugins.rs` must match on staging, `setup` and `about` rules. Entries are `plugin:<name>/<id>` (id `[A-Za-z0-9._-]+`) in picker rows, `.default` and tab names; an unresolved id is ignored. Plugin rows are never in failover, WRR, limited marks or handoff. `add <source>` tries a bundled name, then an existing local folder, then git, HTTPS only (`https://…`, or `owner/repo` → `https://github.com/owner/repo.git`). `add` runs the new plugin's `rows` once (10 s) so macOS's first-run scan is paid at install. `lib/plugins.sh` and `tui/src/plugins.rs` must match on this rule, the name/id checks and the parse rules, and both must never follow a symlink on `rm`.
  Optional `manifest` is data-only `key=value` (`api=1`, comma-separated `hooks`, `after`, `before`, `team=1`), never sourced. `wrap` runs enabled plugins in name order, then stable before/after hints (any cycle keeps name order with one warning), then `<providers dir>/plugins.order` overrides; `ai plugin order [names...]` prints/saves it. Hook calls have no tty and a 10 s timeout; bad/failing/slow responses are skipped atomically with one warning. `lib/shim/` finds the real agent on PATH excluding every spelling of the shim directory, applies env/unset/arg/settings/plugin-dir session-locally, and merges Claude settings into a temporary mode-600 file with jq (objects deep merge, arrays stack, later scalars win, env instructions overlay settings). Without jq, settings lines are skipped with a warning; other instructions and existing flags survive. Single-owner `statusLine`/`outputStyle`/`theme` conflicts ask on stdin/stderr once per key/pair; no terminal or `AI_YES=1` means later wins with warning. Choices are `key<TAB>chosen<TAB>earlier<TAB>later` in `plugins.owners` (`ai plugin owners [reset]`). Team mode calls only `team=1` hooks. Launchers prepend the shim and set `AI_WRAP_ENTRY`/`AI_WRAP_TEAM` only when wrap is declared; TUI only checks for a declaration and embeds the shared bash scripts, never resolving manifest/order policy itself. See `docs/plugins-v2.md`; absolute agent paths and replacement PATHs bypass shims.
- **Providers file:** `~/.config/ai-launcher/providers` (override with `$AI_PROVIDERS`), with lines `name<TAB>command<TAB>label`. Only `_ai_put` writes it, and it keeps line order.
- **Launch commands:** the saved string is the user's own config, so it runs through `bash -c` like a shell alias, with extra args passed as `"$@"`. Both bash and the TUI go through `lib/run.sh` (embedded by the TUI): if bash cannot find the command's first word, it runs with `"$SHELL" -ic` (zsh/bash, not on Windows) so rc aliases and functions work.
- **Delete is permanent:** `cla rm` and TUI delete log the account out and remove `<cla root>/<name>` (no trash); deleting a codex/gemini provider also removes its own `$AI_ACCOUNTS/<agent>/<name>`, never `~/.codex` / `~/.gemini`. Validate the name first, and never follow a symlink out (remove only the link).
- **Trust hooks:** `_ai_trust_<name>_has <dir>` and `_ai_trust_<name>_add <dir>`. `<dir>` is the resolved path (`pwd -P`), because agents store `getcwd()`.

- **TUI shares config:** `tui/` must keep reading and writing the same files and formats as the bash tool (providers file, failover order and flag, limited marks, handoff files), so both stay usable together. New TUI-only state goes in new files beside these, never in new columns of the shared files.

## Bash 3.2 rules

macOS ships bash 3.2, so do not use:
- associative arrays (`declare -A`)
- `mapfile` / `readarray`
- `read -i`
- `${var,,}` / `${var^^}`
- `declare -g`
- `$EPOCHSECONDS`
- `&>>`
- negative array indexes

Use `date +%s` for the current time. Use `${arr[@]+"${arr[@]}"}` to expand arrays that may be empty. Run the tests with `/bin/bash` on a Mac.

## Rules

- **Never lose user config.** Edit other tools' JSON only through `_ai_json_edit`. It writes to a temp file, checks the result is non-empty, then writes back in place to keep permissions. Change only the one key you need.
- **Never widen trust beyond the exact folder,** and never override an explicit untrusted choice (`DO_NOT_TRUST`, `trust_level = "untrusted"`).
- **No network calls.** Usage must come from local files the agents already write. Three exceptions: the update notice (bash and TUI) runs `npm view ai-launcher version` at most once a day into the shared `<state>/ai-launcher/update-check` cache, off with `AI_LAUNCHER_NO_UPDATE_CHECK=1`; the TUI's opt-in Auto decision model (`.model` file) runs the user's own `claude -p --model <m>` on a background thread with a 20 second timeout, falling back to round-robin, and `ai plugin add|update` with a git source (`git clone --depth 1`, `git pull --ff-only`), only when the user runs it, never in the background. A plugin's own code may use the network only inside an approved `setup` (cliproxy's release download and checksum fetch) or its own actions. Never add a fourth.
- **Portable.** Guard optional or OS-specific commands with `has <cmd>`: fzf, jq, tmux, `caffeinate`, `security`. For dates use `date -r` with a `date -d @` fallback. Don't use `stat` (its flags differ between macOS and Linux).
- **Rows run in parallel** (background jobs in `_ai_rows`). Row functions must not prompt, and must finish quickly even when files are missing.
- **Windows (Git Bash):**
  - Paths handed to native programs go through `native_path`, which turns them into `C:/...`.
  - Never read `/dev/tty`. Pickers draw on stderr and read from stdin.
  - Keep LF endings in scripts and CRLF in `.cmd` files (see `.gitattributes`).
  - Check for Windows with `is_windows`.
  - Cross-agent trust sharing is off there until each agent's Windows path format is verified.
- **Width:** pad shown text with `pad` (counts characters and ignores color codes), not `printf %-Ns`, which counts bytes.

## Verify a change

```bash
bash tests/check.sh                 # must print "all passed"
/bin/bash tests/check.sh            # macOS: same on bash 3.2
for f in bin/ai lib/*.sh plugins/*.sh lib/shim/*; do bash -n "$f"; done
```

For the Rust TUI:

```bash
cd tui && cargo fmt --check && cargo clippy -- -D warnings && cargo test
```

Add a check to `tests/check.sh` for any new behaviour. Tests must use the fake `$HOME` the script sets up, and never real config files.

To try the numbered menu, run with fzf hidden: `PATH=$PWD/bin:/usr/bin:/bin ai`. Choosing `q` exits without starting anything.

## Regenerate the screenshot

Run `ai` in tmux against fake demo accounts (set `CLA_ROOT`, `CODEX_HOME` and `AI_PROVIDERS` to temp folders), then capture it with `tmux capture-pane -e -p`. Convert the ANSI output to HTML and screenshot it with headless Chromium. Use only fake emails such as `alice@example.com`.
