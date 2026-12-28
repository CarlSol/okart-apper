# Broen mellom nettsiden og appen

Appen er et tynt skall rundt nettsiden `https://omap.stromberg.no`. Alle skjermer er nettsidens. Appen gjør det nettsiden ikke kan: følger løpet med skjermen av, piper, rister og lagrer.

**Appen er fasit for løpet.** Siden husker ingenting. Den spør om hele tilstanden hver gang den vises, og hvert tredje sekund så lenge den synes. Beskjedene appen sender av seg selv, er bare et vink om å spørre med en gang. Går en tapt, gjør det ingenting.

`bro.json` har ett eksempel på hvert kall og hvert svar. **Både siden og appene prøves mot den.** Den kopieres hit fra et annet sted, så ikke endre den her.

## Slik sendes meldingene
Alle meldinger er tekst med JSON.

| | Siden til appen | Appen til siden |
|---|---|---|
| Android | `okartApp.postMessage(tekst)`, laget med `WebViewCompat.addWebMessageListener` | `replyProxy.postMessage(tekst)`, som siden får i `okartApp.onmessage` |
| iPhone | `webkit.messageHandlers.okartApp.postMessage(tekst)` | `evaluateJavaScript("okartHendelse(…)")`, med teksten som en JSON-streng |

```
siden spør:     { "v": 1, "id": 7, "hva": "lop.knapp", "data": { … } }
appen svarer:   { "v": 1, "id": 7, "ok": true, "data": { … } }
          eller { "v": 1, "id": 7, "ok": false, "feil": "finnes-ikke" }
av seg selv:    { "v": 1, "hva": "lop.hendelse", "data": { … } }
```

- `id` er et helt tall siden velger. Send det tilbake uendret.
- **Svar på alt**, helst innen ett sekund. Siden gir opp etter fem. Unntaket er `posisjon.be` og `varsler.be`, der løperen må svare telefonen først.
- Svar i den rekkefølgen spørsmålene kom.
- `null` er et riktig svar når det ikke er noe å si.

## Sikkerhet
Dette må være på plass før noe annet:

1. **Bare `https://omap.stromberg.no` får svar.** På Android står adressen i `allowedOriginRules`. På iPhone sjekkes `frameInfo.securityOrigin` for hver melding. Ingen jokertegn, ingen `http`, og ikke den gamle adressen `o-kart.stromberg.no`.
2. **Bare siden selv, aldri en ramme i den:** `isMainFrame`. Bruk ikke `addJavascriptInterface`, for den gjelder alle rammer og alle adresser.
3. **Bare vår egen adresse åpnes i appen.** Alt annet åpnes i nettleseren. Innloggingen er en kode på e-post, på vår egen side. `/inn/google`, `/inn/microsoft` og `/logginn` går til andre adresser, og Google slipper ikke innlogging inn i apper. Trykker løperen der, viser appen `inn_epost_tekst`.
4. **Det siden sender, kan være feil.** `id` på et løp blir et filnavn, så godta bare en UUID med små bokstaver. `sti` må begynne med `/vis?`, og appen setter selv adressen foran. `lenke.ut` tar bare `https`. `navn` i `fil.lagre` skal ikke ha skråstreker. Er noe galt, svar `ugyldig`.
5. Skriv aldri posisjon, spor eller navn i loggen.

## Kallene
Det som står foran punktumet, er navnet i `kan`. En app som mangler en gruppe, tar den ikke med i `kan` og svarer `ukjent`.

| Kall | Hva appen gjør | Svar |
|---|---|---|
| `app.hei` | Det første siden spør om | `app` er `android` eller `iphone`. `utgave` er utgaven av appen. `kan` sier hva den kan, og i hvilken utgave |
| `posisjon.be` | Spør løperen om lov, hvis telefonen ikke har spurt før | `ja`, `omtrentlig`, `nei` (kan spørres igjen), `aldri` (må endres i innstillingene) eller `av` (slått av på hele telefonen) |
| `posisjon.start`, `posisjon.stopp` | Sender `posisjon.ny` hvert sekund så lenge siden synes, også når løperen står stille. Den siste målingen sendes med en gang når den er under ti sekunder gammel. To `start` er som én | `null` |
| `varsler.be` | Spør om lov til å vise varsler | `ja`, `nei` eller `aldri` |
| `lop.klar` | Ser over telefonen, uten å spørre løperen om noe | `posisjon` og `varsler` som over, eller `ikke-spurt`. `volum` er hvor høyt varslene blir, 0 til 100. På Android følger det trinnet løperen har valgt, 100, 75, 50 eller 25, for appen skrur selv opp. Med hodetelefoner er det lyden for medier. `sparing` er sann når telefonen kan stoppe appen |
| `lop.start` | Starter et løp. Går det et annet, avsluttes det først. Kommer samme `id` en gang til, er det det samme løpet, og ingenting skjer | Løpet, eller `posisjon-nei`, `posisjon-av`, `fullt`, `ugyldig` |
| `lop.tilstand` | Uten `id`: det nyeste løpet, med `side` | Løpet, eller `null` når det ikke finnes |
| `lop.videre` | Følger løperen igjen etter at appen har vært stoppet. Tiden imellom, `[sist, nå]`, legges til i `hull` | Løpet |
| `lop.knapp` | «Jeg er ved posten». Siden har alt spurt en gang til når telefonen var i tvil | Løpet |
| `lop.hopp` | Løperen gir opp å finne post `i` | Løpet |
| `lop.hjelp` | Løperen har sett hvor hen er på kartet | Løpet |
| `lop.avslutt` | Løperen gir seg. `tid` er bare med når løpet skal regnes som slutt tidligere, etter at appen har vært stoppet lenge | Løpet |
| `lop.spor` | Målingene reglene trodde på, fra nummer `fra`, høyst 2 000 om gangen. Siden spør igjen til lista er tom | `[tid, x, y, feil]` for hver |
| `lop.alle` | Løpene til `hvem`, med `side` | En liste |
| `lop.slett` | Sletter løpet og sporet for godt | `null` |
| `lyd.prov` | Spiller en lyd og rister | `hort` er sann når lyden ble spilt og volumet er over 0 |
| `innstillinger.apne` | `posisjon`, `varsler`, `strom` eller `lyd`. Er posisjonen slått av på hele telefonen, åpnes den innstillingen. `lyd` er lydstyrken, ristingen og «Prøv varslene». En app som ikke har den, svarer `ugyldig` | `null` |
| `fil.lagre` | Lagrer teksten i `data` som en fil løperen kan finne igjen, eller åpner delearket | `null` |
| `lenke.ut` | Åpner adressen i nettleseren, **også når den er vår egen**. Uten det åpner appen seg selv | `null` |

Fra appen, av seg selv: `lop.hendelse` når noe skjer i løpet, `lop.gps` når `slag` endres, og `posisjon.ny`. Alle tre sendes bare når siden synes.

## Løpet
Alle kallene som gjelder ett løp, svarer med det samme:

| Felt | Hva |
|---|---|
| `id`, `hvem` | Slik siden sendte dem. `hvem` er den som er logget inn, og kan være `null` |
| `gaar` | Sann når appen følger løperen akkurat nå. Usann når løpet er slutt, **og når telefonen har stoppet appen midt i det** |
| `tilstand` | `{ start, slutt, tatt, hull, hjelp }`, den samme som i reglene (`android/regler/` og `apple/Regler/`). `m` og `feil` er bare med når telefonen visste hvor den var |
| `sist` | Når appen sist fulgte løperen, i ms |
| `hendt` | Det siste som skjedde: `{ hva, i, tid }`, eller `null` |
| `gps` | `god`, `grov` (større feil enn `grov` i reglene) eller `borte` (ikke noe nytt på ti sekunder). `feil` er meter, eller `null` |
| `side` | Bare i `lop.alle` og i `lop.tilstand` uten `id`. Det siden sendte i `lop.start`, tatt vare på uten å bli lest |

I `lop.start` følger dessuten `pakke` med løypa, se `felles/pakke/format.md`, og `sti`, siden appen åpner når løperen trykker på varselet.

- Et felt som er `null`, kan like gjerne mangle.
- Alle tider er millisekunder siden 1970, og kommer fra klokka på telefonen.
- `i` er plassen i `p` i løypa.
- Et trykk som ikke gjelder lenger, gjør ingenting. GPS-en kan ha tatt posten like før, eller løpet kan være slutt. Svar med løpet slik det er.

## Slik oppfører appen seg
**Lyd og risting.** Bare appen spiller lyd i et løp. Siden er stille. Kraftig er det vanlige. Varselet ved en post varer i under tre sekunder, og kommer høyst én gang til: ved riktig post bare når løperen fortsatt står der. Det slutter når løperen er 15 meter videre, trykker på skjermen eller åpner appen. Løperen velger lydstyrken i fire trinn, og ristingen for seg. Mønstrene og trinnene står i `felles/lyd/varsling.json`. På Android åpner `innstillinger.apne` med `lyd` de innstillingene.

| Når | Lyd i `felles/lyd/` |
|---|---|
| Løpet starter, eller følges igjen | `start` |
| En post er tatt, også med knappen | `post` |
| Mål, eller løperen avslutter | `mål` |
| Løperen er ved en post som ikke er den neste | `feil` |
| Posisjonen har vært borte i to minutter | Bare risting, én gang |

**Lagring.** Tilstanden skrives til fil hver gang noe skjer, og sporet hvert femte sekund. De 20 siste løpene til hver person beholdes.

**Appen stoppes av telefonen.** Når den åpnes igjen, er `gaar` usann og `sist` tiden den stoppet. Den begynner ikke å følge løperen av seg selv. Siden sender `lop.videre`, eller spør løperen først når det er mer enn ti minutter siden. Starter Android tjenesten igjen av seg selv, prøver den å gå videre med det samme løpet, og legger tiden imellom til i `hull`. Får den ikke bruke posisjonen fra bakgrunnen, viser den varselet `stoppet_tittel`, så løperen kan åpne appen. Hva telefonene gjør her, må prøves.

**Hvilken side som åpnes.** Er det et løp som går eller ble avbrutt, eller et som er slutt uten at siden har spurt etter det siden, åpnes `sti`. Ellers åpnes `/`. Siden viser da løpet eller resultatet av seg selv.

**Tilbake-knappen på Android** går ett steg tilbake i historikken i nettvisningen. Siden bruker den til å lukke ark, og spør før et løp avsluttes. Er det ingen historikk igjen, legges appen bort uten å stoppe løpet.

**Sider i appen.** Hva som virker hvor, står i `funksjoner.md`. Alle sidene på `omap.stromberg.no` vises i appen, også tegning, løyper, utskrift og «Samle inn». Løpene og innloggingen ligger i appen og ikke i nettleseren, så løperen skal aldri sendes dit. Bare lenker til andre steder åpnes i nettleseren.

**Filer.** «Åpne rute fra fil» er en vanlig filvelger på siden. På Android må appen lage den selv, og slippe gjennom alle filer: telefonen kjenner ikke .gpx, .tcx og .fit. `fil.lagre` skal gi en fil som kan åpnes igjen samme sted.

**Det nettsiden må ha.** Siden bruker det en vanlig nettleser har, og vet ikke om appen mangler det. Appen må derfor gi: `<a download>` med en `blob:`, også når lenken ikke står på siden, `print()` med `afterprint`, `navigator.share`, `navigator.clipboard.writeText`, `navigator.wakeLock`, spørsmål med `confirm()`, `beforeunload`, og `target="_blank"` som en ny fane oppå siden, for siden under kan holde på med et kart som ikke er lagret. På Android gjør `android.js` og `Tillegg.kt` dette. På iPhone har WKWebView noe av det selv.

### «Samle inn»: sporet med skjermen av
Gruppen `logg`. Eksemplene står i `bro.json`. Når `kan` har `logg`, skal siden aldri holde skjermen på, og aldri åpne innsamlingen i nettleseren.

| Kall | Hva appen gjør | Svar |
|---|---|---|
| `logg.start` | Begynner å huske alle stedene GPS-en gir, ett i sekundet, i sin egen prosess. Et varsel står i statuslinjen med «Stopp». To `start` med samme `id` er som én, og er turen avbrutt, går den videre i det samme sporet. En ny `id` avslutter den forrige turen | Tilstanden |
| `logg.tilstand` | Turen med `id`, eller uten `id` den som går eller den siste. `side` er bare med uten `id` | Tilstanden, eller `null` |
| `logg.punkter` | Stedene fra nummer `fra`, høyst 2 000 om gangen. Siden spør igjen til lista er tom | `[tid, lengde, bredde, feil]` for hvert |
| `logg.merk` | Bytter ut `side`. Der legger siden det den må huske om den blir lukket: hva som logges, når det begynte, og hvor mange steder den har brukt | `null` |
| `logg.stopp` | Avslutter turen. Sporet blir liggende | Tilstanden |
| `logg.slett` | Sletter sporet for godt. Siden gjør det når alt er lagret som funn. Glemmer den det, sletter appen det etter 30 dager, i en jobb som går én gang i døgnet. Er telefonen slått av og på imens, skjer det neste gang appen åpnes. På iPhone er det ingen slik jobb: der skjer det neste gang appen åpnes etter 30 dager | `null` |

- **Appen siler ikke.** Også grove steder er med. Siden bruker de samme reglene som når skjermen er på, men med `tid` fra stedet, og ikke klokka nå.
- **Slik våkner siden:** `logg.tilstand`, så `logg.punkter` fra det nummeret som står i `side`, og hvert sted gjennom det samme som `posisjon.ny`. Bare stedene fra `logg.punkter` skal bli til stier og ruter. Ellers kommer noen to ganger.
- **`logg.endret`** kommer når turen er slutt, også når løperen trykker «Stopp» i varselet. **`logg.gps`** kommer når posisjonen blir borte eller kommer tilbake. Appen rister selv, for skjermen er av.
- **Uten nett** er alt som før: kartet og sidene ligger i nettvisningens lager, og sporet i appens filer. Appen sender aldri sporet noe sted.
- **Trykk på varselet**, eller på appen mens en tur går, åpner `sti`. Den må begynne med `/vis?`, og siden må selv gå rett tilbake i innsamlingen når `logg.tilstand` sier at en tur går på kartet.

**Når siden bruker dem:**

| Når | Kall |
|---|---|
| Løperen begynner på «Samle inn» | `posisjon.be`, `varsler.be`, og så `logg.start` med en ny `id`. Den samme turen dekker hele innsamlingen: «Logg sti», «Husk hvor vi har vært», «gå rundt» og stein-modus |
| Siden åpnes, lastes på nytt eller vises igjen | `logg.tilstand`, og så `logg.punkter` fra det siden har brukt |
| Mens siden synes | `logg.punkter` hvert annet sekund eller så. `posisjon.ny` brukes bare til prikken på kartet og til siktet |
| Løperen begynner på, bytter eller slutter med en sti, og hver gang siden har brukt nye steder | `logg.merk`, etter at stien er lagret som kladd. Da blir ikke steder brukt to ganger om siden lukkes imens |
| `logg.endret` med `gaar: false` | Hent resten av stedene, lagre det som er gått, og vis at innsamlingen er slutt |
| Innsamlingen avsluttes | `logg.stopp`, hent resten, lagre, og så `logg.slett` |

- **`hvem`** er den som er logget inn. Er `hvem` i svaret en annen, skal siden ikke vise eller bruke turen.
- **Tid:** `tid` er klokka på telefonen i ms, og stedene kommer i rekkefølge. Et opphold på mer enn 15 sekunder er et hull. Regn aldri hvor gammelt et sted fra `logg.punkter` er: `Posisjon.ta()` ville kastet alt som er eldre enn ti sekunder.
- **Uten app, eller uten `logg` i `kan`:** alt er som i dag. Siden bruker nettleserens posisjon, holder skjermen på, og sier det til løperen. Tekster om at skjermen må være på, skal bare vises da.
- **Svarer appen `posisjon-nei` eller `posisjon-av`**, vises den samme hjelpen som ellers når posisjonen er av. Svarer den `fullt`, må løperen få vite at telefonen er full.

### Innlogging med Google og Microsoft
Gruppen `inn`, foreløpig bare i prøveutgavene. `inn.start` med `hvem` (`google` eller `microsoft`) og `til` (stedet på siden som skal åpnes etterpå) åpner telefonens nettleser, og svarer `null`. Uten `inn` i `kan` viser siden bare koden på e-post.

- **Appen begynner:** den lager en tilfeldig hemmelighet på 32 byte og sender bare avtrykket (SHA-256) til tjeneren. Hemmeligheten ligger i en av appens egne filer til svaret er kommet, for telefonen kan stoppe appen imens.
- **Svaret** kommer på appens egen adresse, med en engangskode eller et ord om hva som gikk galt. Har ikke appen begynt på noe, eller er det gått elleve minutter, skjer ingenting. Et svar virker én gang.
- **Appen bytter selv** koden og hemmeligheten mot en økt, og legger den i nettvisningen. Siden får aldri se hverken koden eller hemmeligheten.
- **Hvorfor ikke i den ekte appen ennå:** en annen app på telefonen kan ta den samme adressen. Den får ikke brukt koden vår, men kan lure noen til å begynne innloggingen der. Med en https-adresse gir telefonen svaret bare til vår app.

## Når den ene er eldre enn den andre
1. Ukjente felter overses, begge veier. Et kall fjernes aldri, og et felt skifter aldri betydning.
2. **Gammel app, ny side:** mangler `lop` i `kan`, løper man med skjermen på, og siden ber løperen oppdatere appen.
3. **Tallene i reglene** følger med i `r` i løypa. Appen bruker dem, og har ingen egne.
4. **Endres selve regelen**, øker siden kravet til `kan.regler`. En app som bare kan den gamle, faller tilbake til punkt 2.
5. Får en app med ny utgave av et kall det gamle, gjør den det gamle.

## Prøv den
- **I hver app:** les `bro.json` i en prøve. Gi appen teksten i `send`, og se at svaret har samme form som `svar`. `valgfritt` er feltene som kan mangle i `data`. `ord` er alle ordene som kan stå i et felt.
- **I emulator og simulator:** `prove/` er en liten side som gjør alle kallene og viser om svarene er riktige. Bare i prøveutgaven svarer appen selv på `https://omap.stromberg.no/bro/prove/` med filene i `felles/bro/`, og slipper da ikke forespørselen ut på nettet. Slik er adressen den samme som ellers, og låsen trenger ikke noe unntak. Med `?auto` starter den av seg selv, og `document.title` blir `bestått` eller `feilet`.
- **Et helt løp uten innlogging:** `prove/lop.html` lager en løype rundt der løperen står. I prøveutgaven svarer appen med den på `/vis?prove`, siden `sti` må begynne med `/vis?`. «Spill av» går til `/ruter?prove`, som er `prove/ruter.html`. Med `&hav=1` brukes løypa i `bro.json`, som hører til `felles/spor/`. Uten nett svarer appen ikke, så siden må komme fra nettvisningens eget lager, som den ekte.
