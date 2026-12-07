# TimerHub 0.5.0

Samler visningen fra **BigWigs**, **EXBoss** og **Northern Sky Raid Tools** i fire områder du styrer selv:

| Område | Innhold |
|---|---|
| Timere | Boss-timere (BigWigs + EXBoss, slått sammen) og NSRT-assignments (lilla) |
| Cast-varsler | Casts EXBoss oppdager, bl.a. trash i M+ (ikon/ring/castbar blir én bar) |
| Tekstvarsler | BigWigs-meldinger og EXBoss sentrert tekst, slått sammen |
| Nedtelling | Store tall for det som skjer innen noen få sekunder |

## Plassering
`/th unlock` (eller Innstillinger > Plassering) viser de fire boksene med koordinater.
- **Dra** med musa. Med «Fest til rutenett» legger boksen seg på nærmeste rutenettlinje.
- **Klikk** på en boks og bruk **piltastene** (1 px), eller **Shift + piltast** (10 px).
- **Høyreklikk** sentrerer boksen vannrett. **Shift + høyreklikk** setter den tilbake til standard.
- **X/Y-glidere** under Innstillinger > Plassering gir nøyaktige verdier (avstand fra skjermens midtpunkt).
- `/th grid` slår rutenettet av/på. Den røde streken er skjermens midtlinje.
Piltastene virker ikke i kamp.

## Innstillinger
`/th` åpner menyen (også under Esc > Options > AddOns > TimerHub):
- **Generelt:** flytt områdene, test, skala, font, bar-tekstur, sammenslåingsvindu
- **Timere / Cast-varsler / Tekstvarsler / Nedtelling:** størrelse, antall, retning m.m.
- **Skjul originaler:** slå av visningen i hver addon, mens data, lyd og stemmer fortsetter

Kommandoer: `/th unlock`, `/th lock`, `/th test`, `/th status`, `/th debug`, `/th clear`, `/th reset`.

## Feilsøking: /th debug
Viser hvilke addons som er funnet, hvilke «Skjul»-valg som er på, og for hver kobling
hvor mange ganger den er brukt og hvor mange ganger den har skjult noe (kall / skjult).
- **0 kall:** addonen har ikke vist noe av den typen ennå (gjelder bare ekte boss-/trash-kamper, ikke testmodus).
- **Kall, men 0 skjult:** «Skjul»-valget er av.
- **Rød linje:** koblingen er borte (TimerHub prøver å legge den på igjen automatisk).

## Viktig
- Skjulingen gjelder bare **nye** timere/varsler fra ekte kamper. Testbarer og forhåndsvisninger
  fra BigWigs (`/bw`) og EXBoss sine innstillinger går utenom og vil fortsatt vises.
- Ikke skru av barer/varsler *inne i* BigWigs eller EXBoss. Da sender de ingenting.
  Bruk «Skjul originaler» i TimerHub i stedet.
- EXBoss sine timerbarer må være slått PÅ i EXBoss for at timerne skal komme gjennom.
- BigWigs-visningen kobles på først når BigWigs-kjernen lastes (når du går inn i en instans).
- Valg av evner, navn og stemmer gjøres fortsatt i hver addon.

## Ikke med (ennå)
- Auraer: BigWigs sine er private auras (beskyttet av Blizzard og kan ikke flyttes),
  og NSRT sender ikke ut aura-data på en måte vi kan lytte på.
- Nameplate-ikoner, InfoBox, proximity og NSRT sine notater/ready check.

## Duplikater (Innstillinger > Duplikater)
- **Vis bare én addons timer per evne:** har BigWigs og EXBoss timer for samme evne,
  vises bare den foretrukne addonen sin – også når tidene er ulike.
- **Foretrukket addon:** BigWigs eller EXBoss. Styrer også navn og ikon.
- **Respekter det du har slått av i BigWigs:** har du slått av bar eller melding for en evne
  i BigWigs, skjules den også når EXBoss sender den. Gjelder når evnen har en vanlig spell-ID
  (ikke rene Blizzard-timeline-timere, der ID-en er skjult av spillet).
- EXBoss sin nedtelling blir aldri en bar, så en bar du har slått av i EXBoss forblir av.

## Slik slås ting sammen
1. Samme Blizzard timeline-ID (sikrest, fungerer med secret values)
2. Samme spell-ID innenfor sammenslåingsvinduet
3. Samme tekst innenfor vinduet (når teksten ikke er secret)
Tekst og ikon hentes fra BigWigs først, så EXBoss, så NSRT.
