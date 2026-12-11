# TimerHub 0.6.0

Gathers the displays from **BigWigs**, **EXBoss** and **Northern Sky Raid Tools** into five areas that you control:

| Area | Contents |
|---|---|
| Timers | Boss timers (BigWigs + EXBoss, merged) and NSRT assignments (purple) |
| Emphasized timers | Timers move here from Timers when they are about to happen (default: 10 sec or less) |
| Cast alerts | Casts detected by EXBoss, including trash in M+ (icon/ring/castbar become one bar) |
| Text warnings | BigWigs messages and EXBoss centered text, merged |
| Countdown | Big numbers for whatever happens within the next few seconds |

## Positioning
`/th unlock` (or the **Unlock boxes** button in the settings window) shows the five boxes with their coordinates.
- **Drag** with the mouse. With "Snap to grid while dragging" on, the box snaps to the nearest grid line.
- **Click** a box and use the **arrow keys** (1 px), or **Shift + arrow key** (10 px).
- **Right-click** centers the box horizontally. **Shift + right-click** resets it to the default.
- **X / Y fields** in each area's **Position** section take exact values (offset from the screen center).
  The same section has **Center horizontally** and **Default position**.
- `/th grid` toggles the grid. The red line is the screen's center line.
The arrow keys don't work in combat.

## Settings
`/th` opens TimerHub's settings window (Esc > Options > AddOns > TimerHub has a button for it too).
Hover a setting for an explanation; a cog next to a setting opens more options for it.
- **General:** unlock the boxes, test mode, scale, merge window, grid, reset everything
- **Appearance:** the look shared by every area: font, outline (none / outline / thick / monochrome),
  text shadow, bar texture, background, border, icon on/off and side, spark, drain or fill,
  and the colors for boss timers, your NSRT assignments, cast alerts and urgent bars
- **Timers / Emphasized / Cast alerts / Text warnings / Countdown:** size, count, direction and text
  (name and time size, offset and alignment), plus:
  - **Style:** turn on **Use own style** to give this area its own font, outline, texture, etc.
    instead of the Appearance page
  - **Position:** exact X / Y, center, default position
- **Sources:** duplicates between addons, and hiding each addon's own display while data,
  sound and voices keep working

The Appearance page and each area page have a **Reset page** button (positions are kept);
General has **Reset all settings** (everything, including positions).
Commands: `/th unlock`, `/th lock`, `/th grid`, `/th test`, `/th status`, `/th debug`, `/th clear`,
`/th reset` (everything back to the defaults, right away).

## Emphasized timers (Settings > Emphasized)
Like BigWigs' emphasized bars: when a timer has **Moves at (sec)** or less left, it leaves the
Timers group and shows in its own group, with its own position, size, font, count and growth direction.
Paused timers stay in Timers. Turn off **Show emphasized group** to keep every timer in Timers.

## Troubleshooting: /th debug
Shows which addons were found, which "Hide" options are on, and for each hook
how many times it has been used and how many times it has hidden something (calls / hidden).
- **0 calls:** the addon hasn't shown anything of that type yet (only real boss/trash fights count, not test mode).
- **Calls, but 0 hidden:** the "Hide" option is off.
- **Red line:** the hook is gone (TimerHub tries to reapply it automatically).

## Important
- Hiding only applies to **new** timers/warnings from real fights. Test bars and previews
  from BigWigs (`/bw`) and EXBoss's settings bypass it and will still show.
- Don't turn off bars/warnings *inside* BigWigs or EXBoss. Then they send nothing.
  Use the **Sources** page in TimerHub to hide them instead.
- EXBoss's timer bars must be turned ON in EXBoss for the timers to come through.
- The BigWigs display is only hooked once the BigWigs core loads (when you enter an instance).
- Ability choices, names and voices are still configured in each addon.

## Not included (yet)
- Auras: BigWigs' are private auras (protected by Blizzard and can't be moved),
  and NSRT doesn't send out aura data in a way we can listen to.
- Nameplate icons, InfoBox, proximity, and NSRT's notes/ready check.

## Duplicates (Settings > Sources)
- **One timer per ability:** if BigWigs and EXBoss both have a timer for the same ability,
  only the preferred addon's is shown – even when the times differ.
- **Preferred addon:** BigWigs or EXBoss. Also controls name and icon.
- **Respect BigWigs' settings:** if you have turned off the bar or message for an ability
  in BigWigs, it is also hidden when EXBoss sends it. Applies when the ability has a normal spell ID
  (not pure Blizzard timeline timers, where the ID is hidden by the game).
- EXBoss's countdown never becomes a bar, so a bar you turned off in EXBoss stays off.

## How things are merged
1. Same Blizzard timeline ID (most reliable, works with secret values)
2. Same spell ID within the merge window
3. Same text within the window (when the text isn't secret)
Text and icon are taken from BigWigs first, then EXBoss, then NSRT.
