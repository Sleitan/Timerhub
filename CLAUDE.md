# TimerHub: notater for Claude Code

TimerHub er et lett retail-WoW-addon (Lua, Interface 12.x / Midnight) som samler timere,
varsler, nedtellinger og cast-varsler fra BigWigs, EXBoss og Northern Sky Raid Tools (NSRT)
i fire egne visningsområder, slår sammen duplikater og kan skjule originalvisningene
(lyd og stemmer fortsetter). Brukerdokumentasjon: README.md (norsk).

- GitHub: https://github.com/Sleitan/Timerhub (bruker Sleitan)
- Repo-roten ER addon-mappa (TimerHub.toc ligger i roten).
- Installert kopi i spillet:
  `/home/simen/Faugus/battlenet/drive_c/Program Files (x86)/World of Warcraft/_retail_/Interface/AddOns/TimerHub`

## Første oppgave: få repoet på GitHub
1. `git init -b main` og `git remote add origin https://github.com/Sleitan/Timerhub.git`
2. `git fetch origin`. Har repoet allerede commits (README/LICENSE fra opprettelsen),
   så rebase oppå `origin/main` i stedet for å force-pushe. Ved konflikt i README.md: behold vår.
3. Første commit, så `git push -u origin main`.
4. Spør Simen før force-push, valg av lisens, eller å erstatte den installerte addon-mappa
   med en symlink til repoet (praktisk for utvikling, men den sletter den installerte kopien).

## Filer
- `TimerHub.toc`: lasterekkefølge; Core → Display → Options → Sources/* → Init
- `Core.lua`: felles tilstand, sammenslåing og dedup
- `Display.lua`: de fire områdene (timere, cast-varsler, tekstvarsler, nedtelling)
- `Options.lua`: innstillingspanel; `Init.lua`: oppstart, hendelser, `/th`-kommandoer, Blizzard-CVars
- `Sources/BigWigs.lua`, `EXBoss.lua`, `NSRT.lua`, `Blizzard.lua`: én kobling per kilde
- SavedVariables: `TimerHubDB` (ligger i WTF/, aldri i repoet)

## Lærdom fra utviklingen
- BigWigs: lytt via `BigWigsLoader.RegisterMessage` (alltid lastet): `BigWigs_StartBar`,
  `BigWigs_StopBar`, `BigWigs_Message`, `BigWigs_StartCountdown`. `eventId` på bar-start
  (arg 8 eller 9) er Blizzards encounter-timeline-ID, den sikreste nøkkelen for å matche på
  tvers av addons, også når andre verdier er secret values.
- `BigWigs:GetPlugin()` gir bare en kopi. Ekte Bars-plugin kommer som argument i
  `BigWigs_BarCreated`. Ekte Countdown-plugin: søk rekursivt i `BigWigs:GetPluginOptions()`
  etter `handler` med `moduleName == "Countdown"`.
- BigWigs Messages har ingen ekte referanse: skann `UIParent:GetChildren()` etter navnløse
  frames (FULLSCREEN_DIALOG, 2000x80, frame level 20/30) og hook OnShow. Sjekk alltid
  `frame.IsForbidden and frame:IsForbidden()` først, pakk resten i `pcall`, maks 5 skann per
  økt (beskyttede Blizzard-frames som butikk-UI kaster ellers feil).
- NSRT: `NSAPI.RegisterCallback(target, event, callback, owner)` sender et ekstra argument
  som forskyver parameterne.
- Status: BigWigs, EXBoss og Blizzards egne varsler er bekreftet i raid/dungeon.
  NSRT-reminders er ikke bekreftet i ekte kamp.
- Det fantes en Lua-testharness (mocket WoW-API) tidligere, men den er ikke med her.
  Lag gjerne en ny under `tests/`.

## Kilder til de andre addonene
- https://github.com/BigWigsMods/BigWigs
- https://github.com/Reloe/NorthernSkyRaidTools
- https://github.com/Ex-wind/EXBOSS
