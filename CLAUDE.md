# TimerHub: notes for Claude Code

TimerHub is a lightweight retail WoW addon (Lua, Interface 12.x / Midnight) that gathers timers,
warnings, countdowns and cast alerts from BigWigs, EXBoss and Northern Sky Raid Tools (NSRT)
into five display areas of its own, merges duplicates and can hide the original displays
(sound and voices keep working). User documentation: README.md.

- GitHub: https://github.com/Sleitan/Timerhub (user Sleitan), remote `git@github.com:Sleitan/Timerhub.git` (SSH)
- The repo root IS the addon folder (TimerHub.toc is in the root).
- Installed copy in the game:
  `/home/simen/Faugus/battlenet/drive_c/Program Files (x86)/World of Warcraft/_retail_/Interface/AddOns/TimerHub`
- The SSH key has a passphrase, so the user pushes themselves (`git push`).
- Ask the user (Sleitan) before force-pushing, choosing a license, or replacing the installed addon
  folder with a symlink to the repo (handy for development, but it deletes the installed copy).

## Files
- `TimerHub.toc`: load order; Core → Display → Widgets → Options → Sources/* → Init
- `Core.lua`: shared state, merging and dedup
- `Display.lua`: the five areas (timers, emphasized timers, cast alerts, text warnings, countdown).
  Bar groups share `NewGroup`/`StyleGroup`/`RefreshGroup`; each group picks its entries with an
  `Accept*(e, rem)` function. A timer is in either `bars` or `emph`, based on `db.emph.threshold`.
- `Widgets.lua`: widget kit for the settings window (EllesmereUI-like look, own palette). Controls are
  data specs (`type`, `text`, `path` into `TH.db` or `get`/`set`, `cog`, `disabled`, `hidden`, `rerender`)
  laid out by `UI.Container` with pooled frames.
- `Options.lua`: the settings window (`/th`) and its pages as data, plus a small page in Blizzard's
  AddOns settings that opens it; `Init.lua`: startup, events, `/th` commands, Blizzard CVars
- Settings: shared look in `db.style`; each area has `style = { override = ... }` and `TH:Style(key)`
  resolves it. Reset with `TH:ResetSettings(key)`, which works in place (tables others hold stay valid).
  Bump `TH.DB_VERSION` only with a step in `TH.Migrate`; never wipe saved settings.
- `Sources/BigWigs.lua`, `EXBoss.lua`, `NSRT.lua`, `Blizzard.lua`: one hook per source
- SavedVariables: `TimerHubDB` (lives in WTF/, never in the repo)
- Tests: `lua5.1 tests/run.lua` (settings data) and `lua5.1 tests/smoke.lua` (loads the whole addon
  against a mocked frame API and clicks through every settings page). Run both after changes.
- Hook labels (`TH.Wrap`/`TH.Hidden`) double as `TH.stats` keys read by `/th debug` in Init.lua:
  keep them identical across files. Labels containing `(` are helper hooks, shown only when they fail.

## Lessons from development
- BigWigs: listen via `BigWigsLoader.RegisterMessage` (always loaded): `BigWigs_StartBar`,
  `BigWigs_StopBar`, `BigWigs_Message`, `BigWigs_StartCountdown`. `eventId` on bar start
  (arg 8 or 9) is Blizzard's encounter timeline ID, the most reliable key for matching
  across addons, even when other values are secret values.
- `BigWigs:GetPlugin()` only returns a copy. The real Bars plugin arrives as an argument in
  `BigWigs_BarCreated`. Real Countdown plugin: search `BigWigs:GetPluginOptions()` recursively
  for a `handler` with `moduleName == "Countdown"`.
- BigWigs Messages has no real reference: scan `UIParent:GetChildren()` for unnamed
  frames (FULLSCREEN_DIALOG, 2000x80, frame level 20/30) and hook OnShow. Always check
  `frame.IsForbidden and frame:IsForbidden()` first, wrap the rest in `pcall`, max 5 scans per
  session (protected Blizzard frames like the shop UI throw errors otherwise).
- Keyboard: `SetPropagateKeyboardInput` is protected in combat. Set it to true when a frame takes
  the keyboard (out of combat) and release keyboard frames on `PLAYER_REGEN_DISABLED`, or a frame
  can swallow every key press in combat. WoW edit boxes don't lose focus on outside clicks: use
  `GLOBAL_MOUSE_DOWN` and save on focus loss.
- Tooltips: `GameTooltip:SetText` errors on anything but a string; labels can be functions
  (`UI.TextOf` resolves them).
- NSRT: `NSAPI.RegisterCallback(target, event, callback, owner)` passes an extra argument
  that shifts the parameters.
- Status: BigWigs, EXBoss and Blizzard's own warnings are confirmed in raid/dungeon.
  NSRT reminders work in NSRT's test run (`/ns` > Reminders > "Test Active Reminder", or
  Timeline > "Play Preview"; it calls `NSI:StartReminders(1, true)`, which shows reminders the same
  way as a real fight) but are not confirmed in real combat yet.

## Sources for the other addons
- https://github.com/BigWigsMods/BigWigs
- https://github.com/Reloe/NorthernSkyRaidTools
- https://github.com/Ex-wind/EXBOSS
