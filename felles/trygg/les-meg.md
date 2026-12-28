# Trygg trening på telefonen til et barn

Et barn har med en telefon i lomma. Så lenge treningen går, sender appen hvor telefonen er, så en trener og foresatte kan se det. Barnet har ingen konto, og appen spør aldri om alder. Ingen kan skrive til hverandre.

**Delen er av til tjeneren slår den på.** Appen har ingen egen bryter: den gjør ingenting før tjeneren har godtatt en kode, og en tjener med delen av svarer 503.

`tjener.json` har ett eksempel på hvert kall til tjeneren. `bro.json` har kallene mellom siden og appen, i samme form som i `felles/bro/bro.json`. Begge appene prøves mot dem.

## Det som aldri må brytes
1. **«Sendt» står aldri uten et svar fra tjeneren** der `hjelp.id` er tallet telefonen sendte i `h`.
2. **«Treneren ser hvor du er»** står bare når tjeneren har svart det siste minuttet, den har et sted som er under halvannet minutt gammelt, og en trener har siden åpen.
3. **Ordet «OK» brukes aldri om et barn.**
4. **Et varsel synes hele tiden**, også når telefonen er låst. Navn på folk står aldri der.
5. **Når det er slutt, er alt borte fra telefonen**: billetten, køen, navnene og nummeret. Et sted ligger aldri på telefonen i mer enn to timer mens appen går.
6. Steder, navn, koder og billetter skrives aldri i loggen, og står aldri i en adresse.

## Mellom appen og tjeneren
`POST /t/ny` med koden gir en billett. `POST /t/send` med billetten i `Authorization` sender en melding. Bare appen sender, aldri siden.

| Felt i meldingen | Hva |
|---|---|
| `n` | Nummeret, 1, 2, 3 … Lagres før det brukes. Det samme nummeret to ganger teller én gang |
| `naa` | Klokka til appen når den sender. Tjeneren retter de andre tidene med den |
| `p` | Stedene siden sist: `[tid, bredde, lengde, feil]`. Høyst 120, og minst fem sekunder mellom dem |
| `b`, `g` | Batteriet i prosent, og GPS-en: `god`, `grov` (over 25 meter), `borte` (ingen måling på 30 sekunder) eller `av` |
| `h` | 0, eller tiden da barnet holdt inne hjelpeknappen |
| `ko` | Hvor mange andre meldinger som venter |

| `hva` i svaret | Appen gjør |
|---|---|
| `vent` | Viser navnet på telefonen. Sender ingen steder |
| `send` | Sender hvert `om` sekund, og hvert `stille` når barnet har vært innenfor 15 meter i ett minutt. Da måler GPS-en hvert 20. sekund i stedet for hvert |
| `hvil` | Barnet er inne. GPS-en slås av, og køen med steder slettes. Spør i ti minutter i tilfelle treneren trykket feil |
| `slutt` | Sletter alt og slutter |

- **Uten nett** legges meldingene i kø, én fil for hver. Når nettet er tilbake: den nyeste først, så resten fra den eldste, én i sekundet. Tjeneren tar imot 120 i minuttet, og et rop om hjelp skal aldri stå bak i den køen.
- **Et sted lagres med en gang det er tatt**, også før det er lagt i en melding. Drepes appen, er høyst det siste stedet borte, rundt fem sekunder, og resten er med i den første meldingen etterpå. Et sted som er med to ganger, har den samme tiden.
- **Et svar** må ha `fikk` lik nummeret på meldingen. Et hotellnett som svarer 200 med noe annet, er ikke et svar.
- **401** avslutter. **400** kastes. **413** deles i to. Alt annet beholdes og prøves igjen hvert femte sekund.
- **Hjelp** sendes med en gang, også uten posisjon, og så hvert tiende sekund. Den går foran en melding som alt er på vei.
- **Klokka** til appen bygger på tiden siden telefonen ble slått på, og hopper ikke når noen stiller telefonen. Etter en omstart av telefonen regnes den ut på nytt, og går aldri bakover.
- **Slutter av seg selv** elleve minutter etter at barnet kom inn, og etter 24 timer uten et eneste svar når barnet ikke har bedt om hjelp.

## Mellom siden og appen
Siden viser alt, og appen er fasit. Har `app.hei` `trygg` i `kan`, skal siden **ikke** sende selv, og ikke be om posisjonen på egen hånd. Den spør `trygg.tilstand` hvert sekund så lenge den synes.

| Kall | Hva appen gjør |
|---|---|
| `trygg.bli` | Blir med på koden. Kan ta åtte sekunder, så siden må vente i minst tolv. Lov til posisjonen må være gitt først, med `posisjon.be` og `varsler.be` |
| `trygg.tilstand` | Sier hvordan det står. Ble appen stoppet, går den videre når siden spør |
| `trygg.hjelp` | Barnet har holdt inne knappen i ti sekunder. Siden passer på tiden. To kall er som ett |
| `trygg.lukk` | Barnet har sett at det er slutt. Da er `hva` `kode` igjen |
| `trygg.stille` | Hjelpeknappen på en side holdes, og går foran varslene om poster. `data` er `{ ms }`, et helt tall fra 0 til 15000, ellers er svaret `ugyldig`. Appen stopper varselet som spilles, og begynner ikke på noe nytt før tiden er ute eller `ms` er 0. Det siste kallet gjelder. Posten tas som vanlig, og et varsel som ble holdt tilbake, spilles ikke etterpå. Svaret er `null`, også når ingen løper |

De andre svarer med det samme. Fra appen, av seg selv: `trygg.endret`, som et vink om å spørre med en gang.

| Felt | Hva |
|---|---|
| `hva` | `kode` (ikke med), `vent`, `send`, `hvil` eller `slutt` |
| `grunn` | Bare ved `slutt`: `ferdig`, `nei` (foresatte sa nei), `fjernet` (treneren koblet fra) eller `gammel`. Vises i ti minutter |
| `navn`, `barn`, `ser`, `folger`, `telefon`, `kart` | Slik tjeneren sa det sist. Når treningen er slutt, er `telefon` alltid `null`: nummeret er slettet |
| `hjelp` | `null`, `sender`, `ikke`, `sendt` eller `kommer` |
| `mangler` | Ett minutt etter et rop: `fatt` når ingen trener har fått det, `svar` når ingen har svart. Ellers `null`. Da står «Ring treneren» der |
| `vakt` | Så mange trenere får alarmer med skjermen av. `null` når tjeneren ikke sier det |
| `kontakt` | Har tjeneren svart det siste minuttet? |
| `svarFor` | ms siden det siste svaret |
| `nytt` | Har tjeneren et sted som er under halvannet minutt gammelt? |
| `gps` | Som i meldingen |
| `venter` | Hvor mange meldinger som ligger i køen |
| `billett` | Til å hente kartet med `GET /t/kart`, og ingenting annet |

| Nei | Når |
|---|---|
| `kode` | Koden er gal eller for gammel |
| `mange` | Noen har prøvd for mange koder |
| `stengt` | Delen er av på tjeneren |
| `nett` | Ingen kontakt |
| `i-gang` | Telefonen er alt med på en trening |
| `varsler-nei` | Appen får ikke vise varsler. Da ville den sendt uten at noen så det |
| `posisjon-nei`, `posisjon-av`, `fullt`, `ugyldig`, `finnes-ikke` | Som i `felles/bro/bro.md` |

## Når siden ikke kan hentes
Et barn som har gått seg bort, åpner telefonen der det ikke er dekning. Da kan ikke siden hentes, men hjelpeknappen må være der. Appen viser derfor sin egen skjerm med det samme innholdet, uten kart. Den kommer når siden ikke er hentet på tre sekunder, og byttes ut når den er det, men aldri mens noen holder inne knappen.

**Et kort trykk er aldri hjelp, heller ikke på en treg telefon.** Tiden regnes fra fingeren traff til den slapp, ikke fra da appen fikk vite det. Når tiden er ute, venter knappen 0,1 sekund til, så et slipp som ligger i kø, leses først. Et langt trykk går heller ikke tapt.

**Knappen holdes inne i ti sekunder.** Tallene, pipene og ristingen står i `felles/lyd/hjelp.json`, og er de samme som på nettsiden. Pipene går i alarmkanalen på minst et vanlig volum, og volumet settes tilbake etterpå. Så lenge knappen holdes, og mens «sendt» eller «ikke sendt» spilles, er varslene om poster stille. Posten blir tatt som vanlig.

«Ring treneren» åpner telefonappen med nummeret. Appen ringer aldri selv.

# Vakten: alarmen til treneren når skjermen er av

**Stillhet betyr aldri at alt er bra.** Appen til treneren spør tjeneren selv, uten nettsiden, så lenge treningen går. Tjeneren avgjør hva som er en alarm. Bare i prøveutgaven av Android foreløpig, og av til tjeneren slår den på.

`POST /t/vakt` med billetten i `Authorization`, hvert tiende sekund, og hvert femte når noe venter. Inn: `hores`, `hort`, `fatt` og `gjor`. Ut: hele listen over alarmer hver gang. Billetten gjelder bare alarmene på den ene treningen, og innloggingen til treneren er aldri i appen.

| Kall fra siden | Hva appen gjør |
|---|---|
| `vakt.start` | `{ billett, id, navn, adresse }`. `navn: true` viser navnet på en låst skjerm. `adresse` må begynne med `/trygg/trener`. Nei: `ugyldig`, `varsler-nei`, `fullt` |
| `vakt.prov` | Spiller alarmen, og spør i et varsel om treneren hørte den. Svaret teller bare når telefonen faktisk slapp lyden gjennom |
| `vakt.tilstand` | `{ hva, grunn, id, svarFor, ute, andre, prov, hores, navn, alarmer }`. `hva` er `av`, `vakt`, `borte` eller `slutt` |
| `vakt.stopp` | Slår av og sletter |

Fra appen, av seg selv: `vakt.endret`.

| Når | Lyd og risting (`felles/lyd/vakt.json`) |
|---|---|
| Et barn trenger hjelp, eller finner ikke veien | Hvert 8. sekund i ett minutt, så hvert 30., til barnet har fått svar |
| Mistet kontakt med et barn, eller langt utenfor | Hvert 5. minutt til noen trykker «Sett» |
| Treneren har stoppet lyden uten å svare barnet | En påminnelse etter ett minutt, og så hvert minutt |
| Et svar som ikke er kommet fram på 15 sekunder | «Ikke sendt», og så hvert minutt |
| Ikke svar fra tjeneren på 60 sekunder | «Du får ikke alarmer nå», og så hvert 2. minutt. Teksten kommer etter 30 |
| Vakten er over | Én gang |

- Lyden går i alarmkanalen på høyeste volum, og volumet settes tilbake. `fatt` sendes bare når lyden gikk og telefonen slapp den gjennom.
- Stopper en annen trener bare lyden, ringer det videre her. Svarer hun barnet, blir det stille hos alle.
- Dør appen, starter Android den igjen, og den starter selv når telefonen er slått på og låst opp én gang. Går ikke det, sier tjeneren fra til de andre etter 40 sekunder.
