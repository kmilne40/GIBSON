# Changelog

## docker-startup-port-conflict-check-v1

- `docker-ctl.sh start`/`restart` now check all 11 published host ports
  before calling `docker compose up`, instead of letting a collision
  surface as a raw "address already in use" with no indication of which
  port it was or what to do about it. `--auto-port` resolves every
  conflict with the next free port automatically; without it, a
  conflict on a terminal prompts for confirmation of the suggested port,
  and non-interactively it exits with guidance instead of guessing.
  New `check-ports` action runs the same check without starting
  anything.
- Host ports in `docker-compose.yml` are now `${GIBSON_HOST_PORT_*:-default}`
  with the same defaults as before, so an untouched setup behaves
  identically. Any resolved conflict is written to `.env` (new keys
  only, nothing else in that file is touched) -- never to
  `docker-compose.override.yml`, which keeps applying on top untouched
  either way, since the two are independent, stacking Compose layers.
- What's actually published is read back from `docker compose config
  --format json` (Compose's own fully-merged view), not re-implemented
  by hand, and re-checked after every write: if an `override.yml`'s
  `ports: !override` (recommended by that file's own header comment, to
  avoid a merge keeping both the old and new entries and still
  colliding) is pinning a port, this says so plainly instead of
  claiming a fix that wouldn't actually take effect. Also announces the
  final resolved URL/port for all 11 services once `start`/`restart`
  succeeds, so there's one place that shows where everything landed
  instead of having to go hunting through `docker compose ps`.
- Pattern mirrors DVCA's own `start.sh`/`dvca-common.sh` (`--auto-port`,
  the interactive-vs-non-interactive split, `next_free_port`), adapted
  for one Compose service with several ports instead of one `docker run`
  with a handful of flags.

## gibson-mainframe-login-blank-screen-and-startup-fixes-v1

- Fixed the VTAM "Logon Type:" login field wrapping around the entire 3270
  screen buffer (unbounded input field), which caused the screen to blank
  on the first keystroke for real 3270 clients. `render_3270()` now sets
  `bound_input_fields = True`.
- `gibsonctl.sh` no longer passes `--no-tn3270` by default, so the
  dedicated TN3270 listener (port 3270, used by `web3270`/x3270 clients)
  starts automatically.
- `gibsonctl.sh` now resolves `setsid` correctly on macOS by falling back
  to Homebrew's keg-only `util-linux` build when `setsid` isn't already on
  `PATH`. Previously `start`/`restart` failed silently on macOS with
  `setsid: command not found`.
- The non-interactive `--ipl-prestart-console` scripted reply sequence
  (used by `gibsonctl.sh` for automated start/restart) only answered
  IPL replies R01-R05. It now also answers R06 (DVCAPIN) with `SKIP`,
  since the boot sequence added that prompt after the scripted list was
  last updated. Non-interactive starts previously aborted with
  `GIBMCS010E IPL REPLY SEQUENCE ENDED BEFORE COMPLETION` before any
  service came up.
- Fixed an infinite TN3270E telnet negotiation loop in
  `tn3270_server.py`: `_reply_telnet()` always replied `DONT TN3270E` to
  a `WONT`, even when the client was just re-acknowledging a `DONT` it
  had already sent. Paired with a matching bug in the `web3270` bridge,
  this bounced forever at wire speed the moment TN3270E was
  (re)negotiated - reproduced when logging into the ZVM app. The server
  now stops replying once TN3270E is already marked rejected.

## gibson-mainframe-ispf-coordinate-editor-fix-v1

- Added `gibson.render.coordinates` with explicit zero-based and one-based ANSI cursor helpers.
- Added DSLIST layout constants and fixed-width title generation.
- Confirmed DSLIST input reads from the visible `Command ===>` field.
- Removed editor `_ansi_move()` hard-coded one-row correction.
- Added editor physical cursor clamping to visible field width.
- Added regression tests for DSLIST and editor coordinate/no-wrap stability.
- Left Option 5 and language runtimes unchanged.
