# Løypa og klokkepakken

En løype til en klokke er én fil, `.okk`. Appene på telefonen får bare den første delen, som JSON: `pakke` i kallet `lop.start` (se `felles/bro/bro.md`). Kartet på telefonen er nettsidens.

## Filen
| Bytes | Innhold |
|---|---|
| 0–3 | `OKK1` |
| 4–7 | Hvor mange byte JSON-en er. Den mest verdifulle byten først |
| deretter | JSON-en i UTF-8 |
| resten | Kartrutene, PNG etter PNG, i den rekkefølgen `b` sier |

## Løypa
Alt er i et utsnitt der magnetisk nord er rett opp. x går mot høyre og y nedover fra hjørnet øverst til venstre. Begge er **desimeter**.

| Felt | Hva |
|---|---|
| `v` | Utgaven av formatet. Kjenner appen den ikke, skal den si `ugyldig` |
| `id`, `u` | Hvilken pakke det er, og hvilken utgave av den. Den samme løypa får den samme `id` |
| `navn`, `kart` | Navnet på løypa og på kartet |
| `rekke` | 1: postene tas i rekkefølge. 0: løperen velger selv (postplukk) |
| `km` | Lengden. Mangler i postplukk |
| `s` | Bredden og høyden på utsnittet |
| `g` | Tolv tall som gjør GPS om til plass, se `felles/plass/les-meg.md` |
| `p` | Én linje per sted: `[slag, kode, x, y, tekst, symboler]`. Slag er 0 for start, 1 for post og 2 for mål |
| `k`, `kl` | Knekkene i strekene, når løypa har noen. Se «Knekte streker og poeng» |
| `po` | Poengene i postplukk, når postene har ulike poeng. Se «Knekte streker og poeng» |
| `se`, `her` | Hjelp løypeleggeren har slått av. `se: 0` tar bort «Se på kartet» (zoome og flytte), og `her: 0` tar bort «Her er jeg». Bare tallet 0 slår av: mangler feltet, er hjelpen lov. **«Vis veien tilbake» er nødhjelp og kan ikke slås av** |
| `r` | Tallene i reglene, se `felles/fasit/les-meg.md`. Appen har ingen egne |
| `synfart` | 1 når noen har gått over kartet ute, ellers 0 |
| `pass` | Farene løperen må få vite om før start |
| `om` | Linjene om hvem som har laget kartet, og hvor kartdataene kommer fra. **Må kunne leses i appen** |

Bare i filen til klokker:

| Felt | Hva |
|---|---|
| `rute` | Hvor mange punkter en kartrute er, både bredde og høyde |
| `b` | Kartet i én eller flere størrelser. `p` er punkter per 100 meter, `kol` og `rad` er hvor mange ruter det er, og `l` er størrelsen på hver rute i byte, rad for rad. 0 betyr at ruten ikke er med. Et sted i desimeter blir punkt `x · p / 1000` |
| `f`, `fe` | De 14 fargene, for skjermer med få farger og for resten |

En app skal overse felter den ikke kjenner.

## Knekte streker og poeng
**Avtalt 28.12.2026. Ikke bygget i appene ennå.** `v` er fortsatt 1. Uten knekk og poeng er pakken som før.

**Bare apper som sier fra, får feltene:** `POST /k/ny` med `"knekk": 1`, ved siden av `slag` og `sti`. Det betyr at appen forstår `k`, `kl` og `po`. Da tar tjeneren bort «Streken knekker. Følg arket.» og «20 poeng.» fra tekstene, og setningen om knekk fra `pass`, for appen viser det selv. Andre apper får den samme pakken som før, med tekstene.

### `k`
`"k": [[3, 1200, 850, 1340, 900], [7, 2010, 400]]`

- Hver linje har et odde antall tall, minst tre. Det første er nummeret i `p` på stedet strekket går **til**, fra 1 til det siste i `p`. Så kommer x og y for hvert punkt, i den rekkefølgen løperen kommer til dem. Alt er hele desimeter fra det samme hjørnet som i `p`.
- Postene i endene er ikke med. Et punkt kan ligge litt bak en av dem.
- Linjene står i stigende rekkefølge, og hvert strekk er med høyst én gang.
- Alle knekker er med, også de som bare er til pynt. Bare når `rekke` er 1.
- Høyst 8 punkter på et strekk og 200 til sammen. Alle ligger innenfor `s`.
- **Knekken er aldri med i reglene for når en post er tatt.** Fasiten er den samme.
- **Ingenting på skjermen, i lyd eller i risting endrer seg når løperen passerer knekken.** Ellers røper klokka hvor hun er. «Streken knekker» står på samme side som kartet hele strekket.

**En knekk skal aldri tas bort eller forenkles i stillhet.** Er løypa over 12 000 byte, kortes tekstene først. Får den fortsatt ikke plass, sendes den uten `k` og `kl`, som til en eldre app: med «Streken knekker. Følg arket.» først i teksten til posten, med setningen i `pass`, og siden sier fra til den som sender. Det samme gjelder `po`: uten det står «20 poeng.» i teksten. Setningene skal aldri kortes bort. Først når heller ikke det får plass, er svaret 413.

### `kl`
`"kl": [[3, 245]]`

Lengden på strekk som ikke er luftlinja, i hele meter: `[nummeret i p, meter]`. Det er de som går gjennom et passeringssted. En knekk som bare går utenom noe, endrer ikke lengden, og er ikke med her. Meter igjen og antatt tid bruker disse tallene, og luftlinja for alle andre strekk, så klokka og siden svarer likt.

- Nummeret følger de samme reglene som i `k`: fra 1 til det siste i `p`, stigende, og hvert strekk høyst én gang. Meter er et helt tall over 0. Bare når `rekke` er 1.
- Et strekk kan stå i `kl` uten å stå i `k`, for et passeringssted kan ligge på den rette streken. Appen skal godta det.

### `po`
`"po": [0, 20, 1, 30, 0]`

Ett helt tall for hvert sted i `p`, i samme rekkefølge. En post har 1 til 999, og 1 når den ikke har fått egne poeng. Start og mål er 0. Bare når `rekke` er 0.

### Er noe galt
Henger feltene ikke sammen, sier appen `ugyldig`. En rett strek der arket har en knekk, kan gå gjennom noe farlig, så appen gjetter ikke.

### «Se deg for»
Tjeneren tar bort setningen om knekk fra `pass`. Appen skriver selv hvilke strekk som knekker, så løperen får vite det før start.

### Utsnittet
Tjeneren og nettsiden velger kartrutene etter det samme utsnittet som klokka viser, så alle må regne likt:

1. Vinkelen er som før: fra forrige post til neste, rett opp på skjermen.
2. Drei posten før, posten selv og punktene i `k` med den vinkelen, og finn rammen rundt dem. B er bredden og H høyden, i meter. Midten av rammen er midten av skjermen. D er avstanden fra midten til det punktet som er lengst unna.
3. Skalaen på en skjerm med b x h punkter er det minste av h · 0,74 / (H + 60), b · 0,88 / (B + 60) og taket: 1,6 på en rund skjerm og 2,2 på Apple Watch. På en rund skjerm også b · 0,88 / (2D + 60), ellers kan en knekk havne utenfor sirkelen.

Uten knekk er svaret som før. I utsnittet av hele løypa er punktene i `k` med på samme måte som postene. Kartet er med 150 meter ut fra den knekte streken.

Utsnittet av posten har posten i midten, med samme vinkel og skala som strekket, og aldri mer enn 150 meter ut fra posten. Trekanten ved start peker fortsatt mot den første posten, ikke mot den første knekken.

## Stier og farlige steder: «Finn start eller mål»
**Garmin-appen kan dette. Nettsiden lager det ikke ennå.** Har løypa stier, og kan klokka bruke dem, er `veier` 2 i pakken. Da henter klokka to svar til, etter kartet:

| Adresse | Svar |
|---|---|
| `/k/s/<bill>/sti` | `sti`, som JSON |
| `/k/s/<bill>/fare` | `fare`, som JSON |

**`veier` skal aldri være 1.** Garmin-utgave 4 henter stiene når tallet er 1, og den har en feil: er stien nærmere enn 12 meter, kan den vise en strek over et gjerde, vann eller en farlig vei. Den bryr seg bare om nøyaktig 1, så med 2 viser den luftlinje, som før.

`<bill>` er den samme som for kartrutene. Mangler det ene eller det andre, eller er det ødelagt, viser klokka bare retningen og luftlinja. Eldre pakker virker som før.

**Hvert svar kan være på høyst 12 000 byte. Det gjelder også selve løypa.** Klokka har et tak: i simulatoren tok Forerunner 265 imot 14 kB og avviste 18 kB. En løype som er for stor, kommer ikke fram i det hele tatt. Derfor ligger stiene aldri i pakken.

Klokka finner den korteste veien langs stiene. Fra løperen til stien, og fra stien til målet, går den rett, og bare over frie ruter. Er stien nærmere enn 12 meter, regner klokka med at løperen kan være på den, for GPS-en bommer. Er det ikke fritt bort til den, tegner klokka ingen strek dit, og sier «Det kan være gjerde, vei eller vann imellom». En sti det er fritt til, og som ikke er mer enn 12 meter lenger unna, blir valgt først. Den sier alltid «etter kartet», og «Samme vei tilbake» står ved siden av når hun skal til start.

### Hvilke klokker får stiene
Klokka ber om et tall med `POST /k/ny` og `{ "slag": "kart", "sti": 1 }`. `sti` er utgaven av stisøket i appen. 1 er den første som er trygg.

- Er `sti` et helt tall fra 1 og opp, får klokka `veier: 2` og de to svarene.
- Mangler det, eller er det noe annet, får klokka løypa uten `veier`, og `/k/s/…` svarer 404. Det gjelder Garmin-utgave 4 og eldre. Et rart tall skal ikke gi feil.
- Vet ikke tjeneren utgaven lenger, skal den regne med en gammel klokke.
- Finner vi en ny feil i søket, øker klokka tallet, og siden krever det nye.

### `sti`
| Felt | Hva |
|---|---|
| `k` | Kryss og ender: `[x, y, x, y, …]` i desimeter. Høyst 120 steder |
| `e` | Stiene mellom dem: `[[fra, til, x, y, x, y, …], …]`. `fra` og `til` er nummer i `k`, der det første er 0. Tallene etter er punktene på veien, i desimeter. Høyst 200 stier og 800 punkter til sammen |

- Bare stier og veier det er lov og trygt å gå på: ikke motorvei, jernbane, stier som er merket som usikre, eller stier som er spørsmål i «Sjekk». Heller ikke stier i forbudte områder eller over vann uten bro.
- Linjene er forenklet, men aldri mer enn 5 meter fra stien på kartet.
- Er det flere enn det er plass til, tas de som ligger lengst fra løypa, bort først. Blindveier under 30 meter er ikke med.

### `fare`
| Felt | Hva |
|---|---|
| `c` | Hvor stor en rute er, i desimeter. 100 eller mer |
| `x`, `y` | Hjørnet øverst til venstre, i desimeter |
| `b`, `h` | Hvor mange ruter det er bortover og nedover. Høyst 30 000 til sammen: er området større, blir `c` større |
| `r` | Rad for rad, 24 ruter i hvert tall. Hver rad begynner på et nytt tall. Ruten lengst til venstre er den minste biten. 1 er sperret |

- En rute er sperret når noe av dette er i den eller nærmere enn 5 meter: vann, myr en ikke kan gå over, stup og skrenter som ikke er sjekket, bygninger og hager, gjerder en ikke kan passere, dyrket mark, vei det er farlig å krysse, jernbane, og forbudte områder.
- **Er kartet usikkert, er ruten sperret.** Alt utenfor rutenettet er også sperret.
- En sti kan gå gjennom sperrede ruter, for eksempel på en bro. Bare det klokka selv trekker rett fram, må være over frie ruter.

Det største nettet er rundt 11 kB for hvert svar. De ligger på klokka hver for seg, og er bare i minnet mens klokka leter etter en vei.

## Når løypa blir for stor
**Forslag til nettsiden. Den gjør det ikke ennå.** Grensen er på JSON-svaret til klokka, uten kartrutene: `/k/v/…`, i byte som UTF-8. Prøvepakken er på 1 900 byte, så dette gjelder bare løyper med svært mange poster eller lange tekster.

| Størrelse | Hva siden gjør |
|---|---|
| Høyst 12 000 byte | Sender den som den er |
| Mer enn 12 000 byte | Korter den ned i rekkefølgen under, og stopper så snart den er liten nok |
| Fortsatt mer enn 12 000 byte | Sender den ikke, og sier hvorfor |

Slik kortes den:
1. Postbeskrivelsene (`tekst` i `p`) kortes til 60 tegn, så til 30. Et kuttet ord ender på «…».
2. Postbeskrivelsene tas bort. Symbolene og koden blir igjen.
3. Symbolene tas bort.

**Dette kuttes aldri:** poster, plasseringer, reglene (`r`), `se` og `her`, `pass` (farene), `om` (kreditering og kilder), og `veier`. Farene og krediteringen skal kunne leses på klokka uansett.

Det brukeren får vite, på siden før løypa sendes:
- **Når tekstene er kortet:** «Løypa har mange poster, så beskrivelsene er kortere på klokka. Postene og kartet er som før.»
- **Når den ikke kan sendes:** «Løypa er for stor for klokka. Del den i to løyper, eller bruk telefonen.»

Siden bør sjekke størrelsen når løypa lagres, og ikke først når løperen står ute i skogen. Får klokka likevel et svar som er for stort, sier den «Løypa er for stor for klokka.»

## `prove.okk`
Prøveskogen: en pakke til Garmin med kart, laget for å prøve appene. **Kartet er ikke til å løpe etter.** Terreng, stier, hus og bekker er åpne kartdata. Skog, jorder, vann og forbudte områder er oppdiktet.

Kartdata: © Kartverket (CC BY 4.0), © OpenStreetMap-bidragsytere (ODbL 1.0), © NVE (NLOD) og © Statens vegvesen (NLOD). Bearbeidet. Laget med O-map maker av Sondre Strømberg.
