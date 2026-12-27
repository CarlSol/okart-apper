# Varslene

De samme mønstrene på Garmin, Apple Watch, iPhone og Android. Eieren løp med den første utgaven i skogen 26. desember 2026: varslene kom riktig, men var for svake. Disse er laget for vanter, vind og fart. Garmin-appen har dem i `garmin/source/Varsel.mc`.

## Kraftige varsler (standard)
Risting er millisekunder på og av, annenhver gang. Lyd er prosent av tonen løperen har valgt, og millisekunder.

| Når | Slik kjennes det | Risting | Slik høres det ut | Lyd |
|---|---|---|---|---|
| Riktig post | Tre lange støt nesten uten pause | 800, 100, tre ganger | To ganger kort–lang, oppover | 75 % 150, 100 % 350, i de to første støtene |
| Feil post | Tre støt, og så nesten to sekunder stille | 500, 200, 500, 200, 500 | Lang sirene, nedover | 100 % 700, 75 % 900 |
| I mål | Tre lange og ett på to sekunder | 600, 150, 600, 150, 600, 150, 2000 | Fanfare oppover, to ganger | 70, 80 og 90 % 200, 100 % 900, to ganger |
| GPS-en er borte | To små, pause, to små | 300, 150, 300, 800, 300, 150, 300 | Fire korte pip | 85 % 150, 100 % 150, to ganger |
| Start | Ett langt | 1000 | Ett langt | 100 % 1000 |
| Feil vei tilbake | Fire lange, tett | 700, 200, 700, 200, 700, 200, 700 | Opp og ned tre ganger | 100 % 400, 75 % 400, tre ganger |
| Riktig vei igjen | Ett kort | 400 | Ett kort | 100 % 300 |
| Framme | Tre middels | 600, 200, 600, 200, 600 | Oppover, og lang til slutt | 70 % 250, 85 % 250, 100 % 700 |

- **Lengden og rytmen skiller varslene, ikke styrken.** Garmin Forerunner har bare én styrke. Andre klokker og telefoner bruker den høyeste.
- **Oppover er bra, nedover er feil.**

## Varselet skal være ferdig innen 15 meter
Eieren løp med en utgave som gjentok varselet for riktig post. Den pep 4–5 ganger, og fortsatt 50 meter etter posten. Den stoppet først etter 15 meter **pluss** det GPS-en kan bomme (8 til 18 meter), og pipene som alt var satt i gang, gikk ferdig. Nå er det slik:

- **Riktig post varer 2,7 sekunder**, i tre biter på 0,9 sekunder. Appen spiller én bit om gangen.
- **Før hver bit** regner appen ut hvor langt løperen er kommet når biten er ferdig: avstanden fra stedet der varselet begynte + farten × (tiden siden siste GPS-punkt + biten). Blir det over 15 meter, slutter varselet. GPS-feilen legges ikke til.
- **Farten** er avstanden mellom det nyeste GPS-punktet og det som er minst 1,9 sekunder eldre. Vet appen den ikke, regner den med 3 meter i sekundet.
- **Igjen, bare én gang:** 4,5 sekunder etter at varselet begynte, og bare når løperen fortsatt står der: høyst 8 meter unna, og under 1,5 meter i sekundet.
- **Feil post** kommer også bare én gang til, etter 3,6 sekunder, og bare når løperen fortsatt er innen 15 meter.
- **Et trykk på en knapp stopper det.**

| Fart | Biter | Ferdig etter |
|---|---|---|
| 4 m/s | 3 | 2,7 s og 10,8 m |
| 5 m/s | 3 | 2,7 s og 13,5 m |
| 6 m/s | 2 | 1,8 s og 10,8 m |

**Nesten uten pause er riktig, lange pauser er feil.** De andre varslene kommer én gang. «GPS-en er borte» kommer høyst én gang i minuttet, for under trær kommer og går den.

## Ristingen løperen kan velge
Motoren trenger tid på å komme opp i fart. Derfor er støtene lange og pausene korte. Et kort hakk gjør at huden ikke venner seg til ristingen. Løperen prøver fire, og den hun velger, brukes for riktig post.

| Nummer | Navn | Én bit, millisekunder på og av | Biter |
|---|---|---|---|
| 1, standard | Lange støt | 800, 100 | 3 |
| 2 | Uten stopp | 900 | 3 |
| 3 | Veldig lange støt | 1300, 100 | 2 |
| 4 | Raske støt | 350, 100, 350, 100 | 3 |

## Rolige varsler
Et valg løperen kan ta. Kortere støt og pip, og ingenting gjentas. Tallene står i `RIST_ROLIG` og `PIP_ROLIG`.

## Tonen
Løperen kan prøve seks toner og velge: 2000, 2500, 3000, 3500, 4000 og 4500 hertz. Standard er 2500: den likte de fleste best da varslene ble prøvd på en ekte klokke. Den første gjetningen vår, 3500, var feil. Vi fant ingen som har målt hvilken tone som er høyest i en Forerunner. Ørene hører best mellom 2000 og 5000 hertz, og vind er mørk lyd. Hvert varsel går mellom to toner, så minst én av dem skal nå fram.

## Når klokka er stille
Ingen app kan spille lyd eller riste når det er slått av i klokka. Appen sier derfor fra før start når lyd, vibrasjon eller begge er av, og når «Ikke forstyrr» er på.
