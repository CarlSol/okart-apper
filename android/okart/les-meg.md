# O-kart-appen for Android

Appen viser nettsiden `https://omap.stromberg.no`. Når et løp starter, følger appen løperen med skjermen av: den tar imot GPS-en, avgjør når en post er tatt, piper, rister og lagrer. Avtalen med siden står i `felles/bro/bro.md`.

**I et løp blir posisjonen, sporet og tidene på telefonen.** Appen sender dem ingen steder. Bare **Trygg trening** sender hvor telefonen er, og den er av til tjeneren slår den på (se under).

## Prøv appen på din egen telefon
1. Få tak i `okart-prove.apk`. Den ligger under kjøringen «okart» på GitHub (du må være logget inn, og filen er pakket i en zip).
2. Åpne filen på telefonen. Tillat at den installeres, slik det står i `android/les-meg.md`. Har du en eldre prøveutgave, må du slette den først.
3. Du får to ikoner: **«O-kart prøve»** er appen, og **«O-kart prøveløype»** er et lite løp som virker med en gang, uten innlogging.
4. Åpne «O-kart prøveløype» på en bane eller i en park. Trykk «Tillat posisjon», velg «Nøyaktig» og «Når appen er i bruk», og si ja til varsler.
5. Trykk «Start». Se på skissen hvor postene er, slå av skjermen, og legg telefonen i lomma.
6. Raske, lyse pip og to og to støt: posten er tatt. Lange, mørke toner og ett langt støt: du er ved en annen post enn den neste. Fanfare: mål.

## Utgavene
| | `prove` | `ekte` |
|---|---|---|
| Id | `no.stromberg.okart.prove` | `no.stromberg.okart` |
| Prøvesidene fra `felles/bro/prove/` | Ja | Nei |
| Trygg trening | Ja | Nei. Koden ligger i `src/prove`, og `src/ekte/…/Trygg.kt` svarer at telefonen aldri er med |
| Kan ses på med kabel (`chrome://inspect`) | Ja | Nei |

Apk-ene har en ny prøvenøkkel for hvert bygg.

### Til Google Play
Google Play vil ha én `.aab`-fil, signert med opplastingsnøkkelen. Google lager nøkkelen som brukes på telefonene. **Opplastingsnøkkelen og passordet skal aldri inn i prosjektet.**

1. `.github/workflows/butikk.yml` bygger `okart-usignert.aab` når grenen `butikk` pushes. Den ser også etter at Trygg trening ikke er med.
2. Hent filen, og signer den på egen PC: `node android/signer.mjs okart-usignert.aab okart.aab`. Miljøvariablene `OKART_PLAY_NOKKEL`, `OKART_PLAY_ALIAS` og `OKART_PLAY_PASSORD` sier hvor nøkkelen er.

Med Android SDK på maskinen kan `gradle -p android :okart:bundleEkteRelease` gjøre begge deler, med de samme variablene. Mangler de, stopper byggingen og sier hvilke. `OKART_VERSJON` er versjonsnummeret, og må være høyere for hver utgave.

## Slik er den laget
| Fil | Hva |
|---|---|
| `Skall.kt` | Skjermen: nettvisningen, låsen på broen, tillatelsene, og beskjeden når det ikke er nett |
| `Adresser.kt` | Hvilke adresser som vises i appen, og hvilke som åpnes i nettleseren |
| `Bro.kt` | Tar imot kallene fra siden |
| `LopDor.kt` | Veien fra skjermen til løpet, som går i en egen prosess |
| `Lopene.kt`, `Lop.kt`, `Lager.kt` | Løpet og lagringen. Ren Kotlin uten Android, så alt kan prøves uten telefon |
| `LopTjeneste.kt` | Forgrunnstjenesten, GPS-en og varslene |
| `Trygg.kt`, `TryggLager.kt`, `Klokke.kt` | Trygg trening: hva som sendes og når, køen, og klokka. Ren Kotlin uten Android |
| `TryggTjeneste.kt`, `TryggDor.kt`, `Nett.kt` | Tjenesten, varslene og GPS-en til Trygg trening, veien dit fra skjermen, og det eneste stedet i appen som sender noe |
| `Tryggskjerm.kt` | Hjelpeknappen når nettsiden ikke kan hentes |
| `Signal.kt`, `Varsling.kt`, `Videre.kt`, `Varselvalg.kt` | Pip og rist, og innstillingene for dem |
| `Turer.kt`, `LoggTjeneste.kt`, `LoggDor.kt`, `LoggRydd.kt` | Sporet mens noen synfarer, i en egen prosess. `Turer.kt` er ren Kotlin |
| `Tillegg.kt`, `felles/bro/android.js` | Det nettvisningen mangler: nedlasting, utskrift, deling, kopiering og tent skjerm |
| `Ord.kt`, `Telefon.kt` | Ordene fra `felles/tekster/`, og det appen må vite om telefonen |

**Hvem får bruke broen:** bare `https://omap.stromberg.no`, og bare siden selv, ikke en ramme i den. Det er låst tre steder: Android legger broen bare inn på den adressen, `Skall` ser etter en gang til for hver melding, og andre adresser åpnes i nettleseren.

**Innlogging:** en kode på e-post, på vår egen side. Google slipper ikke innlogging inn i apper. Trykker løperen på Google eller Microsoft, sier appen at hen skal bruke den samme adressen med en kode. Da åpnes ingen fremmede sider i appen, og ingen nøkkel til kontoen går gjennom en lenke andre apper kan fange. Skal knappene virke senere, må det være i nettleseren på telefonen, med en engangskode tilbake til appen. Det trenger ny kode på tjeneren.

**Når telefonen stopper appen:** tilstanden er lagret etter hver hendelse, og sporet hvert femte sekund. Android starter ofte tjenesten igjen. Får den bruke posisjonen, går løpet videre av seg selv. Ellers rister telefonen to ganger, og varselet sier «Telefonen stoppet O-kart». Åpner løperen appen, følger den løpet igjen. Et løp som har gått i tolv timer, er glemt og avsluttes.

## Lyd og risting
Kraftig er det vanlige, med de samme tonene og støtene som på iPhone (`felles/lyd/varsling.json`). Ved en post varer det i under tre sekunder. Står løperen fortsatt der etter 4,5 sekunder, kommer det én gang til, og aldri mer. Det slutter når løperen er 15 meter videre (`Videre.kt`), trykker på skjermen eller på volumknappen, eller åpner appen. Målet spilles til fanfaren er ferdig.

- **Lyden går i alarmkanalen** på høyeste volum, også når medievolumet er lavt. Volumet settes tilbake med en gang, også hvis appen ble stoppet midt i.
- **«Ikke forstyrr»** slipper vanligvis alarmer gjennom. Har løperen valgt helt stille, eller slått av alarmer der, kan ikke appen gjøre noe med det.
- **Med hodetelefoner** går lyden bare dit, på nivå med vanlig musikk, og appen skrur aldri opp. Det samme gjelder høreapparat og bluetooth-høyttalere, for appen ser ikke forskjell. Settes de i eller tas ut midt i, bytter lyden vei.
- **Lydstyrken** har fire trinn: Høyest (vanlig), Høy, Middels og Lav. Alarmkanalen står alltid på høyeste, og trinnet demper tonene. Slik blir det likt på alle telefoner. **Ristingen** velges for seg: Kraftig, Rolig eller Av. «Rolige varsler» fra før blir Lav og Rolig.
- **Innstillingene** ligger i `Varselvalg`: hold på ikonet, eller gå til appen i innstillingene på telefonen. Hjelpeknappen i Trygg trening følger dem ikke, for den skal alltid høres.

## Trygg trening
Telefonen til et barn sender hvor den er mens en trening går. Avtalen med tjeneren og siden står i `felles/trygg/les-meg.md`.

- **Den går i sin egen prosess**, `:trygg`, og deler ingenting med løpet. Et løp og Trygg trening kan gå samtidig, og går det galt med den ene, går den andre videre.
- **Ingenting starter før tjeneren har godtatt en kode.** Er delen av, svarer tjeneren nei, og da er det ingen tjeneste, ingen varselkanal og ingen fil.
- **Når Android dreper appen**, starter den ofte tjenesten igjen. Får den bruke posisjonen, går alt videre. Ellers sier den fra til barnet med et varsel, og til treneren med `g: "av"`.
- **Når telefonen slås av og på:** på Android 8 til 10 går den videre av seg selv. Fra Android 11 får ingen app posisjonen før noen åpner den, så barnet får et varsel, og treneren får vite at telefonen ikke måler. Har telefonen skjermlås, skjer dette først når den er låst opp én gang.
- **Tvinger noen appen til å stoppe** i innstillingene, starter ingenting før den åpnes. Da kan ikke appen slette noe heller. Det som er for gammelt, slettes når den åpnes.
- **Prøveutgaven** sender til den ekte tjeneren, unntatt når prøvene i emulator har lagt en annen adresse i appens egne filer.

## Prøvene
`.github/workflows/okart.yml` bygger alt og kjører `prov/lop.mjs` i emulator på Android 11, 14, 16 og 17: alle kallene i broen, fremmede steder, et løp med skjermen av i dyp hvile, et uten nett der appen stoppes to ganger og løpet spilles av etterpå, sporet lagret og åpnet igjen fra filvelgeren, og et der nettsiden krasjer og appen sveipes bort. Svaret og skjermbildene ligger under kjøringen.

`prov/trygg.mjs` prøver Trygg trening på Android 14, 16 og 17 mot liksom-tjeneren i `prov/trygg-tjener.mjs`: låst telefon i dyp hvile, dekningen borte, prosessen drept, telefonen slått av og på, klokka stilt, et løp samtidig, hjelp uten dekning, inne, og nei midt i.

**Emulatoren kan ikke vise** hvordan GPS-en er i skogen, om noen hører pipet, hvor mye strøm det tar, eller hva Samsung og andre gjør med apper i bakgrunnen.
