# Lydene

| Fil | Når |
|---|---|
| `start.wav` | Løpet er i gang: ett langt pip |
| `post.wav` | En post er tatt: to pip oppover |
| `maal.wav` | Mål: en liten fanfare |
| `feil.wav` | En annen post enn den neste: én dyp tone |

Mønstrene som er kraftige nok til skogen, og som alle appene skal over på, står i `varsler.md`.

De er laget av `lag-lyd.mjs` og ligner de samme lydene på nettsiden. Tonene og ristingen står under `lyder` i `felles/bro/bro.json`: `toner` er `[hertz, sekunder]`, og `rist` er ms med risting og stille, annenhver gang.

- Spill dem på volumet for medier. Det er det knappene på siden av telefonen styrer.
- Android: legg filene i `res/raw/` når appen bygges, så de ligger ett sted her. Sett 0 foran i `rist`, for der begynner mønsteret med stillhet.
- iPhone: et varsel kan bruke filen som lyd, for den er under 30 sekunder.
- Endres en lyd, kjør skriptet på nytt og legg de nye sjekksummene i `skript/vakt.json`.
