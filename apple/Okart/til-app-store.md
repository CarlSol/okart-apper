# Fra kode til App Store

Dette er det bare den som eier Apple-kontoen, kan gjøre. Alt gjøres i nettleseren, og ingenting krever Mac. Gjør det i denne rekkefølgen.

1. [Før TestFlight](#1-før-testflight): omtrent 20 minutter
2. [Før App Store](#2-før-app-store): omtrent en time
3. [Barn og posisjon](#3-barn-og-posisjon-det-apple-krever)
4. [Tekst til butikken](#4-tekst-til-butikken)
5. [Bilder til butikken](#5-bilder-til-butikken)

Kontoen, nøkkelen og hemmelighetene hos GitHub er de samme som for måleappen (`apple/les-meg.md`). De skal ikke lages på nytt.

## 1. Før TestFlight

**1. Lag app-id-en til appen.** Åpne [Identifiers](https://developer.apple.com/account/resources/identifiers/list), og trykk **+**.
- Velg «App IDs», «Continue», «App» og «Continue».
- Description: `Okart`. Velg «Explicit», og skriv Bundle ID: `no.stromberg.okart`.
- Kryss av for **«Associated Domains»**. Da åpner lenker til løyper appen.
- Kryss av for **«Time Sensitive Notifications»**. Da kommer varselet om en post også når «Trening» eller «Ikke forstyrr» er på.
- Trykk «Continue» og «Register».

**2. Lag app-id-en til klokka.** Gjør det samme en gang til. Description: `Okart klokke`. Bundle ID: `no.stromberg.okart.watchkitapp`. Kryss bare av for **«HealthKit»**. Klokkeappen er med i pakken, så uten denne går ikke sendingen.

**3. Lag appen i App Store Connect.** Åpne [Apps](https://appstoreconnect.apple.com/apps), trykk **+** og «New App».
- Platforms: «iOS». Name: `O-kart`. Er navnet tatt, bruk `O-kart orientering`. Primary Language: «Norwegian». Bundle ID: `no.stromberg.okart`. SKU: `okart`. User Access: «Full Access».

**4. Gi testeren adgang.** Åpne «Users and Access», velg testeren, og legg til appen «O-kart».

**5. Send prøveutgaven.** Når den som leder arbeidet, sier fra: åpne «Actions» på GitHub, «apple-testflight» og «Run workflow», og velg `prove`. Den heter «O-kart prøve» på telefonen, og har en prøveløype som virker uten innlogging. Legg testeren i en gruppe under «TestFlight», som for måleappen.

**6. Team ID til nettsiden.** De ti tegnene står under «Membership details». Nettsiden må ha dem i filen `apple-app-site-association` før lenker kan åpne appen. De er ikke hemmelige.

## 2. Før App Store

Åpne «O-kart» i App Store Connect.

| Hvor | Hva du velger |
|---|---|
| **Pricing and Availability** | Price: **0 (Free)**. Land: Norge, eller alle |
| **App Information**, Category | Sports. Ikke «Kids» |
| **App Information**, Content Rights | Ja, appen viser innhold fra andre, og vi har lov: Kartverket, OpenStreetMap og de andre kildene er åpne, og står på kartet |
| **App Information**, Age Rating | Se under. Svaret skal bli **4+** |
| **App Information**, Privacy Policy URL | `https://omap.stromberg.no/personvern` |
| **Version**, Support URL | `https://omap.stromberg.no/manual` |
| **App Privacy** | Se under |
| **Business**, Digital Services Act | Apple spør om du er næringsdrivende («trader»). En gratis app uten inntekt og uten firma er det vanligvis ikke. Du må svare selv. Er du det, blir adresse og telefon vist i butikken |
| **App Review Information** | Se under |

### Aldersgrense
Appen skal kunne brukes av alle, også de minste. Svar **nei** eller **«None»** på alt. Da blir den 4+.

| Spørsmålet | Svar | Hvorfor |
|---|---|---|
| Parental Controls, Age Assurance | Nei | Appen har ingen aldersgrense og spør ikke om alder |
| Unrestricted Web Access | **Nei** | Bare vår egen side åpnes i appen. Et ja gir 16+ |
| User-Generated Content | Nei | Kart og løyper deles bare inne i klubben, ikke med alle |
| Social Media, Messaging and Chat | Nei | |
| Shared Location | **Ja** i utgaver med Trygg trening. Nei i utgaver uten | Et ja gir fortsatt [4+](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/) |
| Health or Wellness Topics | Nei | Appen gir ingen treningsråd. Et ja gir 9+ |
| Alt om vold, spill, sex, rus og skrekk | Nei | |

**Ikke velg disse, for de stenger barn ute eller låser appen:** «Override to higher age rating», «Made for Kids» og kategorien «Kids».

### Personvern (App Privacy)
«Do you or your third-party partners collect data from this app?» **Yes.** Nettsiden i appen lagrer opplysninger om den som logger inn. Velg disse, og ikke flere:

| Slag hos Apple | Hva det er hos oss |
|---|---|
| Contact Info: **Name** og **Email Address** | Navnet og e-posten til den som har en konto |
| Identifiers: **User ID** | Kontoen |
| User Content: **Other User Content** | Kart, løyper og rettelser |
| User Content: **Customer Support** | Tilbakemeldinger |
| Usage Data: **Product Interaction** | Hvilken dag du sist var inne |

For hver av dem: brukes til «App Functionality», er knyttet til personen («linked»), og brukes **ikke** til sporing («tracking»). De samme svarene ligger i appen (`App/PrivacyInfo.xcprivacy`), og en prøve ser etter at stedet ikke er med.

**I utgaver med Trygg trening** kommer én linje til: Location: **Precise Location**. Den brukes til «App Functionality», er knyttet til personen, og brukes ikke til sporing. Bare Trygg trening sender posisjonen. I et løp blir posisjonen, sporet og tidene på telefonen, og det som bare er på telefonen, regnes [ikke som samlet inn](https://developer.apple.com/app-store/app-privacy-details/).

Svarene må byttes **samtidig** med at utgaven sendes inn, også om delen er av på tjeneren: Apple svarer ut fra hva appen kan gjøre.

Usikkert: tjeneren husker IP-adressen i ett døgn når noen ber om en kode på e-post. Apple sier at det skal oppgis etter hva adressen brukes til. Vi bruker den bare mot misbruk, og finner ikke noe slag som passer.

### Til den som kontrollerer appen hos Apple
Apple må kunne logge inn, og kontrolløren får ikke kode på vår e-post. Lag en **prøveklubb** på nettsiden med ett kart og én løype, og en lenke som gjør den som bruker den, til løper. Skriv koden fra lenken i feltet for passord, og denne teksten i «Notes»:

> O-kart is a tool for orienteering clubs. The app follows the runner's position during a training run while the phone is locked in a pocket, decides when the runner has reached a control, and alerts with sound and vibration. This runs natively in the app (Core Location, AVAudioSession, notifications) and cannot be done by a website. The maps are shown in a web view that only opens our own domain.
>
> How to test: Open the app, tap "Logg inn", and enter the code from the password field under "Koden i lenken". Open the map and the course, tap "Løp" and "Uten postskjermer". Allow precise location and notifications, and tap "Start". Background location is used only between "Start" and the finish, and the blue indicator is shown the whole time.
>
> The controls are in a forest in Norway, so a video of a real run is attached. The Apple Watch app is included. It runs a workout session so it can follow the run with the wrist down, and saves the workout to Apple Health only if the runner says yes afterwards. It reads nothing from Health. The app has no purchases, ads or tracking. During a run the position stays on the phone.
>
> "Trygg trening" (safe training) lets a coach and guardians see where a child's phone is during a club training. It only starts with a code from the coach, after a guardian has agreed on our website. The phone shows a notification and the blue indicator while it sends, and everything is deleted from the phone when the training ends. It is not an emergency service: the help button only notifies the club's own coach.

Legg ved en kort video fra et ekte løp: start, låst telefon, varselet ved en post, og resultatet.

### Dette kan Apple si nei til
- **«Bare en nettside i en app»** ([4.2](https://developer.apple.com/app-store/review/guidelines/#minimum-functionality)). Derfor må teksten og videoen vise det appen gjør selv: følger løpet med telefonen låst, piper, rister og virker uten nett.
- **Slette kontoen** ([5.1.1](https://developer.apple.com/support/offering-account-deletion-in-your-app/)). Den som kan lage en konto i appen, må lett finne hvor den slettes. En lenke rett til siden der det gjøres, er nok. I dag ligger det under «Hvem har adgang», som åpnes i nettleseren. Der må løperen logge inn på nytt. Nettsiden bør få «Slett kontoen» på en side som vises i appen.
- **Knapper for Google og Microsoft** ([4.8](https://developer.apple.com/app-store/review/guidelines/#login-services)). De må ikke vises i appen, for da må vi også ha innlogging med Apple. Nettsiden skjuler dem.

## 3. Barn og posisjon: det Apple krever
- **Kategorien «Kids» passer ikke.** Den er for barn til og med 11 år, og en app der kan ikke ha lenker ut uten en sperre for voksne. Kravene følger appen videre, [også om vi bytter kategori](https://developer.apple.com/app-store/review/guidelines/#kids-category). Barn kan bruke appen uten den. 4+ er nok.
- **Butikken skal ikke si at appen er for barn.** Ordene «for barn», eller noe som sier at barn er dem appen mest er til, er [bare for «Kids»](https://developer.apple.com/app-store/review/guidelines/#5.1.4). Det gjelder navn, tekst, bilder og ikon. Skriv «klubber, skoler og familier».
- **Barn under 13** har en Apple-konto som en voksen har laget. Den voksne kan måtte godkjenne nedlastingen, og kan slå av posisjon under «Skjermtid».
- **TestFlight er bare for dem over 13 år.** Det er Apples regel. Under prøven må barnet bruke en telefon der en voksen er logget inn.

**Trygg trening sender posisjonen til en trener og foresatte.** Dette må være på plass før en utgave med den slippes. Punkt 3 og filen i punkt 4 er gjort i appen:
1. Løperen får vite hvem som ser den, og sier ja før noe sendes ([5.1.5](https://developer.apple.com/app-store/review/guidelines/#5.1.5)). Er løperen under 13 år, er det i Norge en forelder som må si ja når vi bygger på samtykke ([personopplysningsloven § 5](https://lovdata.no/lov/2018-06-15-38/§5)).
2. Det synes hele tiden at den sendes, og det er lett å slå av.
3. Teksten iPhone viser når den spør om posisjon, sier at treneren og foresatte ser den på Trygg trening.
4. «Precise Location» krysses av under App Privacy og legges i `PrivacyInfo.xcprivacy`, «Shared Location» blir ja under aldersgrensen, og personvernsiden sier hvem som ser den og når den slettes.
5. Appen må ikke selges inn som nødhjelp. Apple godtar ikke posisjon brukt til å tilby redning.

## 4. Tekst til butikken
Et utkast. Apple teller tegn, og alle er innenfor.

**Navn:** O-kart

**Undertittel:** Løp uten postskjermer i skogen

**Kampanjetekst:** Telefonen piper og rister når du er ved posten, også når den ligger låst i lomma. Ingen må ut i skogen for å henge opp og hente inn.

**Beskrivelse:**

> Tren orientering uten å sette ut poster.
>
> Klubben lager et kart og en løype på omap.stromberg.no. Du åpner løypa i appen, trykker Start, låser telefonen og legger den i lomma. Når du er ved posten, piper og rister telefonen så du merker det mens du løper.
>
> • Følger deg med telefonen låst, også uten dekning
> • Sier fra når du er ved posten, ved feil post og i mål, med hver sin lyd og risting
> • Viser etterpå hvor du løp, og tiden på hvert strekk
> • Kart og løyper du har åpnet, virker uten nett
> • Viser ikke hvor du er på kartet. Det er fortsatt orientering
>
> Appen er for klubber, skoler, familier og alle som vil trene orientering. Du trenger en konto, eller en lenke fra klubben din.
>
> Med Apple Watch kan du løpe uten telefon. Klokka viser kartet, rister ved posten og lagrer turen i Apple Helse hvis du sier ja.
>
> I et løp blir posisjonen på telefonen eller klokka. Bare på Trygg trening kan treneren og foresatte se hvor telefonen er, når foresatte har sagt ja. Appen er gratis, og har ingen reklame, ingen kjøp og ingen sporing.
>
> Å følge løpet i bakgrunnen bruker batteri. Lad telefonen før du løper, og se deg for: kartet kan ta feil.
>
> Laget med O-map maker av Sondre Strømberg.

**Stikkord:** `orientering,o-løp,kart,kompass,post,løype,skog,trening,gps,klubb,friluft,rekreasjon,turorientering`

**Hva er nytt:** Den første utgaven.

## 5. Bilder til butikken
Ett sett er nok: 1320 × 2868 punkter, fra iPhone 17 Pro Max eller 18 Pro Max. Apple gjør dem mindre til de andre telefonene. PNG uten gjennomsiktighet, høyst ti.

| Nr. | Skjermen | Teksten over |
|---|---|---|
| 1 | Låst skjerm med «Post 3 er tatt. Neste: post 4» | Telefonen sier fra når du er ved posten |
| 2 | Kartet med løypa | Klubbens eget o-kart |
| 3 | Løpet går: tiden og neste post | Trykk Start, lås telefonen og løp |
| 4 | Resultatet med sporet på kartet | Se hvor du løp, og tiden på hvert strekk |
| 5 | Kartet uten nett | Virker uten dekning i skogen |

Bilde 1 lages alt i prøvene på GitHub. De andre tas i simulatoren når prøveklubben over finnes. **Bruk bare et kart klubben har lov til å vise, og ingen navn på personer.** Kreditering og kilder på kartet må synes.
