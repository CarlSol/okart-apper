# Varslene

De samme mønstrene på Garmin, Apple Watch, iPhone og Android. Eieren løp med den første utgaven i skogen 26. desember 2026: varslene kom riktig, men var for svake. Disse er laget for vanter, vind og fart. Garmin-appen har dem i `garmin/source/Varsel.mc`.

## Kraftige varsler (standard)
Risting er millisekunder på og av, annenhver gang. Lyd er prosent av tonen løperen har valgt, og millisekunder.

| Når | Slik kjennes det | Risting | Slik høres det ut | Lyd |
|---|---|---|---|---|
| Riktig post | Fire raske støt | 400, 120, 400, 120, 400, 120, 400 | Tre ganger kort–lang, oppover | 75 % 150, 100 % 350, tre ganger |
| Feil post | To veldig lange drag | 1500, 300, 1500 | Lang sirene, nedover to ganger | 100 % 700, 75 % 900, to ganger |
| I mål | Tre lange og ett på to sekunder | 600, 150, 600, 150, 600, 150, 2000 | Fanfare oppover, to ganger | 70, 80 og 90 % 200, 100 % 900, to ganger |
| GPS-en er borte | To små, pause, to små | 300, 150, 300, 800, 300, 150, 300 | Fire korte pip | 85 % 150, 100 % 150, to ganger |
| Start | Ett langt | 1000 | Ett langt | 100 % 1000 |
| Feil vei tilbake | Fire lange, tett | 700, 200, 700, 200, 700, 200, 700 | Opp og ned tre ganger | 100 % 400, 75 % 400, tre ganger |
| Riktig vei igjen | Ett kort | 400 | Ett kort | 100 % 300 |
| Framme | Tre middels | 600, 200, 600, 200, 600 | Oppover, og lang til slutt | 70 % 250, 85 % 250, 100 % 700 |

- **Lengden og rytmen skiller varslene, ikke styrken.** Garmin Forerunner har bare én styrke. Andre klokker og telefoner bruker den høyeste.
- **Oppover er bra, nedover er feil.**

## Gjentas til løperen har merket det
| Når | Gjentas |
|---|---|
| Riktig post | hvert tredje sekund, tre ganger til |
| Feil post | hvert fjerde sekund, to ganger til |

Det slutter når løperen trykker på en knapp, eller er kommet 15 meter videre, pluss det GPS-en kan bomme. Det varer aldri mer enn rundt ti sekunder. De andre varslene kommer én gang. «GPS-en er borte» kommer høyst én gang i minuttet, for under trær kommer og går den.

## Rolige varsler
Et valg løperen kan ta. Kortere støt og pip, og ingenting gjentas. Tallene står i `RIST_ROLIG` og `PIP_ROLIG`.

## Tonen
Løperen kan prøve seks toner og velge: 2000, 2500, 3000, 3500, 4000 og 4500 hertz. Standard er 3500. **Det er en gjetning:** vi fant ingen som har målt hvilken tone som er høyest i en Forerunner. Ørene hører best mellom 2000 og 5000 hertz, og vind er mørk lyd. Hvert varsel går mellom to toner, så minst én av dem skal nå fram.

## Når klokka er stille
Ingen app kan spille lyd eller riste når det er slått av i klokka. Appen sier derfor fra før start når lyd, vibrasjon eller begge er av, og når «Ikke forstyrr» er på.
