# O-kart på Apple Watch

Klokka henter en løype med fire sifre, og er med hele løpet: kart, risting og pip ved hver post, og veien tilbake hvis løperen går seg bort. **Den er bare prøvd i simulator, ikke på en ekte klokke og ikke i skogen.**

1. [Slik brukes den](#slik-brukes-den)
2. [Barn](#barn)
3. [Det som må inn i prosjektfilen](#det-som-må-inn-i-prosjektfilen)
4. [Filene](#filene)
5. [Prøve](#prøve)
6. [Hvilke klokker](#hvilke-klokker)
7. [Det vi ikke vet før den er prøvd på en klokke](#det-vi-ikke-vet-før-den-er-prøvd-på-en-klokke)

## Slik brukes den
1. Klokka viser fire sifre. Løperen, eller treneren, skriver dem på løypesiden på en telefon. Løypa og kartet kommer over. Etterpå trengs verken telefon eller nett.
2. «Se deg for!» sier hva som er farlig, om kartet er synfart, og hvem som har laget det.
3. **Løp!** virker når GPS-en er klar. Hjulet bytter mellom strekket, posten, hele løypa og sidene med tall. Et trykk på skjermen gjør ingenting under løpet, bortsett fra å stoppe ristingen.
4. Klokka rister og piper ved riktig post, feil post, mål og når GPS-en er borte. Riktig post varer under tre sekunder, og er ferdig innen løperen er 15 meter videre. Blir hun stående, kommer det én gang til. Et trykk på skjermen stopper det. Reglene står i `felles/lyd/varsler.md`. «Lyd og risting» har et rolig valg.
5. Et drag mot venstre gir valgene:
   - **Se på kartet:** hjulet zoomer og fingeren flytter. Den som lager løypa, kan slå det av.
   - **Vis veien tilbake:** kartet med løperen og sporet, og en stor pil langs sporet tilbake til siste post, løypa eller start. Vri hjulet ned for å se hele veien. Den tar aldri en snarvei, og viser ingen pil der GPS-en var borte. Ingen kan slå den av, og den virker også når løpet er avsluttet.
   - «Jeg er ved posten», «Her er jeg», «Hopp over posten» og «Avslutt». Alle spør en gang til.
6. Etterpå kommer tid per strekk. Turen lagres i Trening bare når løperen sier ja, med én runde per post og sporet på kartet.

   Apple Helse kan svare sent eller aldri. Tidene vises derfor med en gang. Svarer ikke Helse, prøver klokka selv én gang til. Etter 25 sekunder står det «Turen er ikke lagret i Trening ennå», med «Prøv igjen» og «Hopp over». Hjelper ikke det, står det at løperen skal slå klokka av og på. Turen ligger på klokka til den er bekreftet lagret eller løperen hopper over, også når appen starter på nytt. Lar treningsøkten seg ikke avslutte, starter klokka ingen ny før den er borte. Løpet går da med posisjonen, varslene kommer som meldinger når armen er nede, og startskjermen sier at klokka bør slås av og på. Turen har et fast merke i Helse, og klokka ser etter merket før hvert nytt forsøk, så den aldri ligger der to ganger.

Stopper appen eller klokka midt i løpet, går det videre når appen åpnes igjen. Er det gått mer enn seks timer, vises resultatet.

## Barn
Appen har ingen aldersgrense. De minste barna er en viktig målgruppe, så teksten er kort og knappene er store.

- **Et barn kan ha klokke uten egen iPhone.** Da er klokka satt opp fra telefonen til en forelder («Apple Watch for barna dine»). Klokka må være Series 4 eller nyere, eller SE, [med mobilnett i seg](https://support.apple.com/no-no/109036). Bare apper som virker uten iPhone-appen, kan brukes der. Derfor står `WKRunsIndependentlyOfCompanionApp` i `Info.plist`, og klokka henter alt selv.
- **Vi velger ikke kategorien for barn («Kids»)** i App Store. Barn kan bruke appen likevel. [Reglene for den kategorien](https://developer.apple.com/app-store/review/guidelines/#kids-category) gjelder også alle senere utgaver, de forbyr lenker ut av appen uten en sperre for foreldre, og de gjør det vanskelig å sende posisjonen til treneren senere. Velg «Sport», og svar slik at aldersmerket blir 4+. Da stopper heller ikke «Skjermtid» den.
- **Skriv ikke «for barn»** i navnet, teksten eller bildene i App Store. Det er forbeholdt Kids-kategorien. «For klubber, familier og nybegynnere» er greit.
- Forelderen kan måtte godkjenne nedlastingen på telefonen sin («Be om å kjøpe»).
- **Ikke bekreftet:** om Helse og treningsøkter virker for andres apper på en slik klokke. Apple skriver ikke noe om det. Går det ikke, sier appen fra. Den følger da løypa med posisjon i bakgrunnen, og sier fra om postene med et varsel.

**Senere: posisjonen live til treneren.** Det er ikke laget. Alle steder vi tror på, går gjennom `gikk()` i `Klokke.swift`, med tid, breddegrad og lengdegrad, så det er der det skal hentes fra. Da må disse endres samtidig: teksten i «Om O-kart», `PrivacyInfo.xcprivacy`, svarene om personvern i App Store og løftet på personvern-siden. Foreldre må si ja først.

## Det som må inn i prosjektfilen
Klokkeappen skal ligge inni iPhone-appen (`apple/Okart/Okart.xcodeproj`). `Klokke.xcodeproj` her er bare til å bygge og prøve den alene, og viser et oppsett som virker: målet `Skall` er en tom iPhone-app med klokka i.

| Hva | Verdi |
|---|---|
| Målet | `OkartKlokke`, type `com.apple.product-type.application`, `SDKROOT = watchos`, `SUPPORTED_PLATFORMS = "watchsimulator watchos"`, `TARGETED_DEVICE_FAMILY = 4`, `SKIP_INSTALL = YES` |
| Eldste utgave | `WATCHOS_DEPLOYMENT_TARGET = 10.0` |
| Id | `no.stromberg.okart.watchkitapp`. Den må begynne med id-en til iPhone-appen, som også står i `WKCompanionAppBundleIdentifier` i `Info.plist` |
| Koden | Hele mappen `../Klokke/App`, som en synkronisert gruppe. `Assets.xcassets` og `PrivacyInfo.xcprivacy` er med der |
| Pakkene | To lokale: `../Regler` (`OkartRegler`) og `../Klokke/Kjerne` (`KlokkeKjerne`). Begge må stå i `packageReferences`, i `packageProductDependencies` til målet, og i `Frameworks`-steget |
| Innstillinger | `INFOPLIST_FILE = ../Klokke/Info.plist`, `GENERATE_INFOPLIST_FILE = NO`, `CODE_SIGN_ENTITLEMENTS = ../Klokke/Klokke.entitlements`, `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` |
| Navnet | `OKART_NAVN` må være satt for klokkemålet også, i alle utgavene. Uten den får appen ikke noe navn |
| Utgaven | `MARKETING_VERSION` og `CURRENT_PROJECT_VERSION` må være like for klokka og iPhone-appen |
| Inn i iPhone-appen | Et `PBXCopyFilesBuildPhase` med `dstPath = "$(CONTENTS_FOLDER_PATH)/Watch"` og `dstSubfolderSpec = 16`, og en avhengighet fra iPhone-målet til klokkemålet |
| Lydene | Trengs ikke. Klokka lager dem selv |
| Prøvekoden | Er bare med når `DEBUG` er satt. Den må ikke være satt i utgaver som sendes noe sted |

**Hos Apple** må id-en `no.stromberg.okart.watchkitapp` lages, med HealthKit krysset av.

## Filene
| Fil | Hva |
|---|---|
| `Kjerne/` | Hele appen uten skjermen, som en Swift-pakke uten noe fra Apple. `Klokke.swift` er hva knappene gjør, hentingen og løpet, `Spor.swift` er veien tilbake, `Tider.swift` er tallene på sidene, `Utsnitt.swift` er hvilken del av kartet som vises, og `Varsel.swift` er lydene og ristingen |
| `App/Motor.swift`, `Okt.swift`, `Posisjon.swift`, `Signal.swift` | Det klokka gir appen: nettet, treningsøkten, GPS-en og kompasset, ristingen og lyden |
| `App/Kart.swift`, `Kartmaler.swift` | Kartet og løypa |
| `App/Foer.swift`, `Lop.swift`, `Tidsider.swift`, `Etterpa.swift` | Skjermene |
| `App/Prove.swift` | Bare i prøveutgaven |
| `Skjermprover/`, `prov.sh`, `prov/tjener.mjs` | En hel tur med trykk i simulatoren, og bilder av alle skjermene |
| `pakke.sh`, `Skall/` | Bygger for en ekte klokke uten signatur, og ser over pakken |

Reglene for når en post er tatt, er de samme som på telefonen (`../Regler`). Knekte streker (`k`, `kl`) og poeng (`po`) tegnes, men er aldri med i de reglene. Klokka sier `"knekk": 1` når den ber om et tall, og viser «Streken knekker» hele strekket, i det hjørnet som dekker minst av strekket. Prøves med `felles/pakke/eksempler/`. Tidene på sidene følger `felles/tider/les-meg.md`, og prøves mot de samme eksemplene som Garmin-appen. Feltene i løypa står i `felles/pakke/format.md`. `se` og `her` er 0 når «Se på kartet» og «Her er jeg» er slått av. Mangler de, er det lov.

## Prøve
```
swift test --package-path apple/Klokke/Kjerne
```

går på Linux på noen sekunder. `.github/workflows/klokke.yml` gjør det ved hver endring, og prøver appen på en liten og en stor klokke. Bildene ligger ved kjøringen på GitHub. Står det `[bare kjernen]` i meldingen, går bare prøvene på Linux. `[ti ganger]` lagrer turer ti ganger på rad på hver klokke. Med begge går bare Linux og lagringen.

### De verste tilfellene
`VersteTests.swift` prøver 60 poster i omvendt og tilfeldig rekkefølge, tett felt, den største løypa formatet tillater, og «Vis veien tilbake» etter 5, 11 og 22 km, med hull i sporet og en omvei. Hvert sekund må klokka bli ferdig i god tid. I simulatoren tegnes kartet med 60 poster, 200 knekker og 22 km spor, og en tur med 8000 steder lagres i Trening. Er det trangt på hele løypa, viser kartet ringen uten poeng eller tall til løperen zoomer inn. Simulatoren er raskere enn en klokke, så tallene sier bare om noe er mye for tungt.

## Hvilke klokker
watchOS 10 og nyere: Series 4 og nyere, SE og Ultra. Series 3 og eldre får den ikke. Bare watchOS 26 er prøvd, i simulator.

## Det vi ikke vet før den er prøvd på en klokke
- **Om ristingen kjennes i fart.** En app kan ikke stille styrken, bare velge mellom Apples ferdige rist. Vi bruker de kraftigste, så tett klokka tar imot dem. Løperen må selv slå på «Tydelig» i Innstillinger, «Lyd og følbar respons». Om det gjelder andres apper også, skriver ikke Apple.
- Om lyden er høy nok, og om den kommer med armen nede. En app kan ikke skru opp lyden selv.
- Hvor god GPS-en er på armen under trær.
- Om appen går videre med armen nede i en hel time, og hvor mye batteri den bruker.
- Kompasset på veien tilbake, og om skjermen kan leses i sol og brukes med våte fingre.
- Om alt virker på klokka til et barn uten egen iPhone.
