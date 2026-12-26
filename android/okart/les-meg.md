# O-kart-appen for Android

Appen viser nettsiden `https://omap.stromberg.no`. Når et løp starter, følger appen løperen med skjermen av: den tar imot GPS-en, avgjør når en post er tatt, piper, rister og lagrer. Avtalen med siden står i `felles/bro/bro.md`.

**Posisjonen, sporet og tidene blir på telefonen.** Appen sender dem ingen steder.

## Prøv appen på din egen telefon
1. Få tak i `okart-prove.apk`. Den ligger under kjøringen «okart» på GitHub (du må være logget inn, og filen er pakket i en zip).
2. Åpne filen på telefonen. Tillat at den installeres, slik det står i `android/les-meg.md`. Har du en eldre prøveutgave, må du slette den først.
3. Du får to ikoner: **«O-kart prøve»** er appen, og **«O-kart prøveløype»** er et lite løp som virker med en gang, uten innlogging.
4. Åpne «O-kart prøveløype» på en bane eller i en park. Trykk «Tillat posisjon», velg «Nøyaktig» og «Når appen er i bruk», og si ja til varsler.
5. Trykk «Start». Se på skissen hvor postene er, slå av skjermen, og legg telefonen i lomma.
6. To pip oppover og to rist: posten er tatt. Én dyp tone: du er ved en annen post enn den neste. Fanfare: mål.

## Utgavene
| | `prove` | `ekte` |
|---|---|---|
| Id | `no.stromberg.okart.prove` | `no.stromberg.okart` |
| Prøvesidene fra `felles/bro/prove/` | Ja | Nei |
| Kan ses på med kabel (`chrome://inspect`) | Ja | Nei |

Begge har foreløpig en ny nøkkel for hvert bygg. Den ekte nøkkelen lages først når appen skal til Google Play.

## Slik er den laget
| Fil | Hva |
|---|---|
| `Skall.kt` | Skjermen: nettvisningen, låsen på broen, tillatelsene, og beskjeden når det ikke er nett |
| `Adresser.kt` | Hvilke adresser som vises i appen, og hvilke som åpnes i nettleseren |
| `Bro.kt` | Tar imot kallene fra siden |
| `LopDor.kt` | Veien fra skjermen til løpet, som går i en egen prosess |
| `Lopene.kt`, `Lop.kt`, `Lager.kt` | Løpet og lagringen. Ren Kotlin uten Android, så alt kan prøves uten telefon |
| `LopTjeneste.kt` | Forgrunnstjenesten, GPS-en og varslene |
| `Signal.kt`, `Ord.kt`, `Telefon.kt` | Pip og rist, ordene fra `felles/tekster/`, og det appen må vite om telefonen |

**Hvem får bruke broen:** bare `https://omap.stromberg.no`, og bare siden selv, ikke en ramme i den. Det er låst tre steder: Android legger broen bare inn på den adressen, `Skall` ser etter en gang til for hver melding, og andre adresser åpnes i nettleseren.

**Innlogging:** en kode på e-post, på vår egen side. Google slipper ikke innlogging inn i apper. Trykker løperen på Google eller Microsoft, sier appen at hen skal bruke den samme adressen med en kode. Da åpnes ingen fremmede sider i appen, og ingen nøkkel til kontoen går gjennom en lenke andre apper kan fange. Skal knappene virke senere, må det være i nettleseren på telefonen, med en engangskode tilbake til appen. Det trenger ny kode på tjeneren.

**Når telefonen stopper appen:** tilstanden er lagret etter hver hendelse, og sporet hvert femte sekund. Android starter ofte tjenesten igjen. Får den bruke posisjonen, går løpet videre av seg selv. Ellers rister telefonen to ganger, og varselet sier «Telefonen stoppet O-kart». Åpner løperen appen, følger den løpet igjen. Et løp som har gått i tolv timer, er glemt og avsluttes.

## Prøvene
`.github/workflows/okart.yml` bygger alt og kjører `prov/lop.mjs` i emulator på Android 11, 14, 16 og 17: alle kallene i broen, fremmede steder, et løp med skjermen av i dyp hvile, et uten nett der appen stoppes to ganger, og et der nettsiden krasjer og appen sveipes bort. Svaret og skjermbildene ligger under kjøringen.

**Emulatoren kan ikke vise** hvordan GPS-en er i skogen, om noen hører pipet, hvor mye strøm det tar, eller hva Samsung og andre gjør med apper i bakgrunnen.
