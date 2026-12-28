# O-kart-appen for iPhone

Appen viser nettsiden `https://omap.stromberg.no`. Når et løp starter, følger appen løperen med telefonen låst: den tar imot GPS-en, avgjør når en post er tatt, piper, rister og lagrer. Avtalen med siden står i `felles/bro/bro.md`, og oppførselen er den samme som på Android (`android/okart/`).

**I et løp blir posisjonen, sporet og tidene på telefonen.** **Trygg trening** sender hvor telefonen er, og den er av til tjeneren slår den på (se under). «Her er jeg» sender stedet når løperen trykker Send.

**Sporet fra «Samle inn»** blir på telefonen til siden sletter det. Glemmer den det, sletter appen det neste gang den åpnes etter 30 dager. Løpene og sporene blir ikke med i sikkerhetskopien (`App/Mapper.swift`).

Det eieren må gjøre hos Apple, og teksten til butikken, står i `til-app-store.md`.

## Prøv appen på en iPhone
Prøveutgaven heter «O-kart prøve» og kommer i TestFlight, slik det står i `apple/les-meg.md`. Du trenger iOS 16 eller nyere. **Hold på ikonet**, så kommer tre valg:

| Valg | Hva |
|---|---|
| Prøveløype | Tre poster rundt der du står, uten innlogging. Gå ut på en bane eller i en park |
| Prøv ristingen | Lås telefonen, og merk deg hvilke av tre prøver som rister. Tar ett minutt |
| Prøv broen | Alle kallene mellom siden og appen |

**Dette må prøves på en ekte telefon**, for simulatoren kan ikke vise det:
1. «Prøv ristingen»: ved ett, to eller tre pip? Svaret avgjør hvilken måte vi beholder.
2. Hører du varselet i lomma, ute, med musikk på og bryteren på lydløs?
3. Går løpet en hel time med telefonen låst, og hvor mye batteri går med?
4. Blir postene tatt i tett skog?
5. Stå stille i fem minutter midt i løpet, og gå så til neste post. Blir den tatt som vanlig? (Se «Strøm».)
6. Trygg trening: en time låst i lomma. Kommer det steder hele tiden, også når barnet står stille, og hvor mye batteri går med?
7. Hjelpeknappen på nettsiden og på vår egen skjerm (flymodus): hører du pipene med bryteren på lydløs, og kommer spørsmålet «Trenger du hjelp?» med VoiceOver?
8. Sveip bort appen midt i et løp. Kommer «Telefonen stoppet O-kart», og går løpet videre når du åpner den?

## Lyd og risting
| | Lyden | Ristingen, kraftig | Ristingen, rolig |
|---|---|---|---|
| Post | Raske, lyse pip | Tre lange støt | To korte støt |
| Feil post | Lange, mørke toner nedover | Ett langt støt | Ett støt |
| Mål | Toner oppover til en lang | Tre korte støt og ett langt | Det samme, kortere |

Ved en post varer varselet under tre sekunder. Det kommer høyst én gang til: ved riktig post bare når løperen fortsatt står der, og ved feil post når hen er i nærheten. Det slutter når løperen er 15 meter videre, tar på skjermen eller åpner appen (`Kjerne/Videre.swift`). Mål gjentas i omtrent ti sekunder.

**Løperen velger selv**, i «Varsler ved postene», som nettsiden åpner med `innstillinger.apne` og `lyd`, eller under O-kart i innstillingene på telefonen. Det løperen velger, høres eller kjennes med en gang. Tallene er de samme som på Android (`felles/lyd/varsling.json`).
- **Lydstyrke:** Høyest (vanlig), Høy, Middels og Lav. Høyest er så høyt som telefonen står. Android skrur opp selv, og det får ikke en app på iPhone, så skjermen sier det. Er lyden på telefonen under 70 %, sier appen fra øverst før start, unntatt når løperen har valgt Middels eller Lav.
- **Risting:** Kraftig (vanlig), Rolig og Av. Med telefonen låst har ristingen fast styrke, så der betyr Rolig én gang i stedet for flere.
- **I hodetelefoner** er lyden aldri høyere enn vanlig musikk.
- **Hjelpeknappen** i Trygg trening følger ikke valget.

**Dette tillater ikke iPhone:**
- **Skru opp lyden.** Bare løperen kan det. Appen kan bare si fra.
- **Stoppe musikken** når appen ikke synes. Den blir dempet så lenge varselet går.
- **Egen risting med telefonen låst.** Core Haptics, der vi velger styrke og lengde selv, [virker bare når appen er på skjermen](https://developer.apple.com/forums/thread/676629).
- **Kraftigere risting i et varsel.** Da er det telefonens egen risting, med fast styrke, og den kan være slått av i innstillingene. Derfor kommer varselet om mål igjen hvert tredje sekund.
- **Bryte gjennom «lyden er av».** Det krever en egen tillatelse fra Apple («Critical Alerts»), som er for helse og fare.
- **Bestemme hvor varselet kommer.** Har løperen Apple Watch på armen og telefonen låst, rister klokka i stedet.

Appen bruker derfor alt på en gang når telefonen er låst: lyd, varsler og telefonens egen risting. Apple sier ikke om den siste virker da. Er svaret i prøven nei, tar vi den bort. Fra iOS 26 finnes også AlarmKit, som ringer til noen trykker. Den er ikke brukt: den må slås av for hver post.

## Når telefonen stopper appen
Løpet lagres hvert sekund. Så lenge det går, ligger det et varsel klart 90 sekunder fram i tid, og det skyves på hele veien. Stopper telefonen appen, kommer det av seg selv: «Telefonen stoppet O-kart». Åpner løperen appen, går løpet videre der det var, og tiden imellom står i resultatet. Starter telefonen appen selv, prøver den å gå videre uten at noen gjør noe. Om iPhone gjør det, må prøves.

## Strøm
GPS-en jobber fullt når løperen er i bevegelse. En post skal aldri gå tapt for å spare strøm.

| Når | Hva appen gjør |
|---|---|
| Løperen har stått stille i to minutter, og målingene er gode | Ber om ti meters nøyaktighet. Målingene kommer like ofte. Full igjen etter 12 meter, eller ved den første dårlige målingen |
| GPS-en har lett i ti minutter uten å finne noe | Hviler halve tiden |
| Appen synes ikke | Sender ingenting til siden |
| Et løp er glemt i tolv timer | Avslutter det |

`strom.sh` måler dette i simulatoren, og tabellen ligger i kjøringen på GitHub. Den viser hva appen ber telefonen om, ikke hvor mye batteri som går med.

## Slik er den laget
| Fil | Hva |
|---|---|
| `Kjerne/` | Broen, løpet, lagringen, ordene, lydene og sparingen. Ingenting fra Apple, så alt prøves på Linux: `swift test --package-path apple/Okart` |
| `App/Skall.swift` | Skjermen: nettvisningen, låsen på broen, spørsmålene, og beskjeden når det ikke er nett |
| `App/Motor.swift` | Løpet på telefonen: klokka, GPS-en, varslene og lagringen |
| `App/Steder.swift`, `Signal.swift`, `Varsler.swift` | Posisjonen, lyden og ristingen, og varslene |
| `App/Proveside.swift` | Prøvesidene og ristprøven. Bare i prøveutgaven |
| `App/Krok.swift` | Valgene og loggen til prøvene i simulator. Tom i utgavene som sendes ut |
| `Okart.xcodeproj` | Skrevet for hånd. Mappene er med hele, så en ny fil blir med av seg selv |

| Utgave | Til | Prøvesider | Nummer |
|---|---|---|---|
| `Debug` | Simulatoren | Ja | 0.9 |
| `Prove` | TestFlight | Ja | 0.9. Kan ikke sendes til App Store ved en feil |
| `Release` | App Store | Nei | 1.0 |

**«Spill av» og «Ruter»** vises i appen, for løpene ligger der og ikke i nettleseren. Filvelgeren er iPhone sin egen. GPX, TCX og FIT står i `Info.plist`, ellers kan de ikke velges.

**Hvem får bruke broen:** bare `https://omap.stromberg.no`, og bare siden selv, ikke en ramme i den. iPhone lar ikke nettvisningen åpne andre adresser (`WKAppBoundDomains`), `Skall` ser etter for hver side og hver melding, og alt annet åpnes i nettleseren. Den samme låsen er det som lar siden virke uten nett.

## Trygg trening
Telefonen til et barn sender hvor den er mens en trening går. Avtalen med tjeneren og siden står i `felles/trygg/les-meg.md`, og oppførselen er den samme som på Android.

| Fil | Hva |
|---|---|
| `Kjerne/Trygg.swift`, `Trygglager.swift` | Hva som sendes og når, køen og klokka. Ingenting fra Apple |
| `App/TryggMotor.swift` | GPS-en, varslene, batteriet og nettet. Koblet på `mottakere` i `Motor.swift` |
| `App/Nett.swift` | Det eneste stedet i appen som sender noe selv |
| `App/Tryggskjerm.swift`, `Kjerne/Hold.swift` | Hjelpeknappen når nettsiden ikke kan hentes. Den holdes inne i ti sekunder, med pip og nedtelling. Tallene er de samme som i `felles/lyd/hjelp.json` |

- **Den har sin egen kø.** Løpet gir den hver måling og går videre med en gang. Et kall som henger, eller en treg fil, merkes ikke i løpet.
- **Ingenting starter før tjeneren har godtatt en kode.** Er delen av, er det ingen fil, ingen posisjon og ingen varsler. Appen har ingen egen bryter.
- **Tiden** bygger på klokka som går siden telefonen ble slått på, så stedene får riktig tid også når noen stiller telefonen.

**Dette er annerledes enn på Android:**
- **Varselet kan sveipes bort.** iPhone har ikke varsler som står fast. Appen legger det tilbake innen et minutt, uten lyd. Det blå merket viser at posisjonen er i bruk når telefonen er låst opp. Skal det stå helt fast på låst skjerm, trengs en «Live Activity», som er en egen del i pakken.
- **Er barnet inne**, ber appen fortsatt om en svært grov posisjon, og bruker den ikke. Ellers setter iPhone appen på vent, og da kan den verken slette seg selv eller begynne igjen når treneren trykket feil. Det blå merket kan stå så lenge, i høyst elleve minutter.
- **Står barnet stille**, kommer målingene like ofte, men med mindre nøyaktighet. Appen får ikke velge hvert 20. sekund uten å bli satt på vent.
- **Stopper telefonen appen**, eller sveiper noen den bort, får barnet «Telefonen stoppet O-kart» etter høyst 90 sekunder. Treneren ser «ikke kontakt». Appen kan ikke sende noe selv før den åpnes.
- **Slås telefonen av og på**, starter ingen app av seg selv, og ingen får et varsel om det. Køen ligger der, og alt går videre når barnet åpner appen.
- **Lyden for «Sendt» og «Ikke sendt»** spiller appen på sin egen skjerm og når telefonen er låst. Står nettsiden der, spiller den lyden selv. Appen lar den spille uten et trykk, og fra iOS 17 også når bryteren står på lydløs. En nettside kan ikke riste en iPhone, så på siden rister det ikke mens knappen holdes, bare når svaret kommer.
- **Hjelpen går foran varslene om poster**, på vår egen skjerm og når siden sier fra med `trygg.stille`. Posten tas som vanlig, og varselet kommer ikke etterpå.
- **Pipene er en del av ett lydspor på ti sekunder**, så de kommer jevnt. En iPhone uten egen risting (Core Haptics) rister grovere.
- **«Ring treneren»**: iPhone viser nummeret og spør før den ringer.
- **«Tillat én gang»** gjelder bare til appen er stoppet. Da spør telefonen på nytt når appen åpnes.

## Klokka i samme pakke
**`apple/Okart/` og prosjektfilen eies av den som lager iPhone-appen. `apple/Klokke/` eies av den som lager klokkeappen.** Trenger klokka noe nytt i prosjektfilen, sier du fra.

Målet `OkartKlokke` i prosjektfilen tar `App/`, `Kjerne/`, `Info.plist` og `Klokke.entitlements` fra `apple/Klokke/`, og reglene. Id-en er `no.stromberg.okart.watchkitapp`. Utgaven, nummeret og navnet følger iPhone-appen, og `pakke.sh` stopper når de ikke er like. Klokka blir med i hver pakke.

## Prøvene
`.github/workflows/okart-iphone.yml` gjør alt dette ved hver endring:
- **Kjernen på Linux:** alle kallene i `bro.json`, alle løpene i `felles/fasit/`, og et løp som stoppes på hvert tredje sekund.
- **Simulator med iOS 26 og 27** (`prov.sh`): spørsmålene om lov, broen, fremmede steder, et helt løp med telefonen låst, et der appen stoppes midt i, et der nettsiden krasjer, og alt uten nett. Bildene ligger under kjøringen.
- **Trygg trening** (`prov-trygg.sh`), mot liksom-tjeneren i `android/prov/trygg-tjener.mjs`: låst telefon, uten dekning, appen stoppet, hjelp, et løp samtidig, inne, og nei midt i.
- **Pakken** (`pakke.sh`): begge utgavene, og at ingenting fra prøvene er med i den til App Store.
