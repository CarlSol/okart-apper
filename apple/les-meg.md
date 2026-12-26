# iPhone og Apple Watch

Selve appen for iPhone ligger i `Okart/`. Se `Okart/les-meg.md`, og `Okart/til-app-store.md` for det som må gjøres hos Apple. Klokkeappen ligger i `Klokke/`, og følger med i den samme pakken.

Resten av denne siden handler om måleappen, «O-kart måling». Den svarer på ett spørsmål: **lar en iPhone en app følge GPS-en, pipe og riste i en hel time med telefonen låst i lomma?** Den gjør det samme som måleappen for Android.

1. [Til den som prøver](#til-den-som-prøver)
2. [Til den som eier Apple-kontoen](#til-den-som-eier-apple-kontoen)
3. [Slik er målingen laget](#slik-er-målingen-laget)
4. [Reglene for løpet](#reglene-for-løpet)

## Til den som prøver
Du trenger en iPhone med iOS 16 eller nyere, og en time ute.

**Installere**
1. Du får en e-post fra App Store Connect. Trykk «Accept Invitation», og logg inn med Apple-kontoen din. Gjør det innen tre dager, for da går den ut.
2. Installer «TestFlight» fra App Store. Det er Apples egen app for prøving.
3. Så kommer en e-post til, fra TestFlight. Åpne den på iPhonen, og trykk «View in TestFlight», «Godta» og «Installer».

**Måle**
1. Lad telefonen, og ta ut laderen. Har du Apple Watch, la den ligge hjemme. Ellers kan klokka ta imot ristingen i stedet for telefonen.
2. Gå ut, og åpne «O-kart måling». Trykk «Prøv signalet», og skru opp lyden med knappen på siden til du hører det godt.
3. Trykk «Start måling». Telefonen spør om to ting:
   - Om den får bruke posisjonen din: velg «Tillat mens appen er i bruk». Står det «Nøyaktig: av», trykker du på det først.
   - Om den får sende varslinger: velg «Tillat».
4. Vent til du hører ett langt pip. Lås telefonen, og legg den i lomma.
5. Gå en tur i en time. Hvert femte minutt piper og rister telefonen to ganger. Tell pipene. Det skal bli 12. Merk deg om den rister hele tiden, eller bare i den første eller siste halvtimen.
6. Når du hører fire pip oppover, åpner du appen og svarer på to spørsmål. Så står svaret øverst.
7. Trykk «Del rapporten», og send den til den som inviterte deg. Stedet er ikke med.

Du kan høre på musikk, ha strømsparing på og bryteren på siden på lydløs. Ikke lad telefonen, og ikke sveip bort appen mens den måler.

Ferdig? Slett appen. Et bygg i TestFlight slutter uansett å virke etter 90 dager.

## Til den som eier Apple-kontoen
Alt gjøres i nettleseren, og det tar omtrent en halvtime. Du trenger ingen Mac, ingen iPhone og ingen sertifikatfil. Trinn 1 til 6 gjør du bare én gang.

**1. Se etter avtaler.** Logg inn på [developer.apple.com/account](https://developer.apple.com/account). Står det en melding om en ny avtale øverst, må du lese og godta den. Under «Membership details» står «Team ID». La siden være åpen, du trenger den i trinn 6.

**2. Lag app-id-en** ([Apples oppskrift](https://developer.apple.com/help/account/identifiers/register-an-app-id/))
1. Åpne [Identifiers](https://developer.apple.com/account/resources/identifiers/list), og trykk **+**.
2. Velg «App IDs» og «Continue». Velg «App» og «Continue».
3. Description: `Okart maaling`. Velg «Explicit», og skriv Bundle ID: `no.stromberg.okart.maaling`.
4. Ikke kryss av for noe annet. Trykk «Continue» og «Register».

**3. Lag appen i App Store Connect** ([Apples oppskrift](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/))
1. Åpne [Apps](https://appstoreconnect.apple.com/apps). Trykk **+** og «New App».
2. Platforms: «iOS». Name: `O-kart måling`. Primary Language: «Norwegian». Bundle ID: den du nettopp laget. SKU: `okart-maaling`. User Access: «Full Access».
3. Trykk «Create». Resten av siden trenger du ikke fylle ut. Den gjelder App Store, ikke TestFlight.

**4. Lag nøkkelen GitHub bruker** ([Apples oppskrift](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api))
1. Åpne [Users and Access](https://appstoreconnect.apple.com/access/integrations/api), «Integrations» og «App Store Connect API».
2. Første gang trykker du «Request Access», krysser av og trykker «Submit».
3. Velg «Team Keys», og trykk «Generate API Key». Name: `GitHub`. Access: **«Admin»**. Trykk «Generate». Med en lavere rolle får ikke GitHub lov til å signere.
4. Trykk «Download». Filen kan bare lastes ned én gang. Den gir full tilgang til kontoen, så send den aldri til noen, og legg den aldri i en chat.
5. La siden være åpen. «Issuer ID» og «Key ID» står der.

**5. Inviter den som skal prøve** ([Apples oppskrift](https://developer.apple.com/help/app-store-connect/manage-your-team/add-and-edit-users/))
1. Velg «People» på samme side, og trykk **+**.
2. Skriv navn og e-post. Kryss av for rollen «Developer», og ikke noe mer. Trykk «Next».
3. Velg bare appen «O-kart måling», og trykk «Invite». Be testeren godta med en gang.

**6. Legg fire hemmeligheter i GitHub** ([GitHubs oppskrift](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments))
1. Åpne prosjektet på GitHub. Trykk «Settings», «Environments» og «New environment». Skriv `testflight`, og trykk «Configure environment».
2. Under «Deployment branches and tags» velger du «Selected branches and tags». Trykk «Add deployment branch or tag rule», skriv `main`, og trykk «Add rule». Da kan ingen andre grener bruke nøkkelen.
3. Trykk «Add environment secret» én gang for hver av disse:

| Name | Value |
|---|---|
| `APPLE_TEAM_ID` | «Team ID» fra trinn 1 |
| `ASC_KEY_ID` | «Key ID» fra trinn 4 |
| `ASC_ISSUER_ID` | «Issuer ID» fra trinn 4 |
| `ASC_KEY_P8` | Alt i filen du lastet ned. Åpne den i Notisblokk, og ta med den første og den siste linjen |

4. Slett filen fra nedlastingsmappen når alt virker. Må du ha en ny, lager du en ny nøkkel.

**7. Send appen.** Åpne «Actions», «apple-testflight» og «Run workflow», la «main» stå, og velg `maaling`. Det tar rundt fem minutter. Etter 10 til 30 minutter til ligger bygget under «TestFlight» i App Store Connect.

**8. Gi bygget til testeren** ([Apples oppskrift](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/))
1. Åpne appen i App Store Connect, og trykk «TestFlight».
2. Trykk **+** ved «Internal Testing». Skriv `Familie`, la «Enable automatic distribution» være krysset av, og trykk «Create».
3. Trykk **+** ved «Testers», kryss av for testeren, og trykk «Add». Er ikke navnet der, har testeren ikke godtatt invitasjonen fra trinn 5 ennå.

Neste gang holder det med trinn 7. Da får testeren den nye utgaven av seg selv.

### Hvorfor slik?
- **Testeren er med på kontoen** (intern). Da slipper vi kontrollen hos Apple, og appen kan prøves samme dag. Rollen «Developer» for én app gir ikke tilgang til nøkler, avtaler eller betaling. Fjern brukeren når prøven er over.
- **Mange testere senere?** Da lager du en gruppe under «External Testing» og deler en åpen lenke. Det første bygget må Apple [godkjenne](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/), og du må oppgi e-post og telefon til dem.
- **Apple oppbevarer sertifikatet** og signerer selv ([cloud signing](https://developer.apple.com/help/account/certificates/cloud-managed-certificates)). Et eget sertifikat ville gitt fire trinn til: en forespørsel laget med openssl, sertifikatet, en profil og et passord. Og alt måtte lages på nytt hvert år.

### Hvis noe stopper
| Det står | Gjør dette |
|---|---|
| «Cloud signing permission error» | Nøkkelen har for lav rolle. Lag en ny med «Admin», og bytt `ASC_KEY_ID` og `ASC_KEY_P8` |
| Noe om «agreement» | Godta avtalen, som i trinn 1. Vent litt, og prøv igjen |
| Finner ikke appen | Sjekk at Bundle ID i trinn 3 er `no.stromberg.okart.maaling` |
| Kom nøkkelen på avveie? | Trykk «Revoke» ved nøkkelen i App Store Connect med en gang, og lag en ny |

## Slik er målingen laget
- **GPS-en startes mens appen synes.** Da holder «Når appen er i bruk», og iPhone viser et blått merke så lenge den går. Vi ber aldri om «Alltid».
- **Appen skriver én linje i sekundet.** Mangler det linjer, sto appen stille. Klokka den bruker, går også når telefonen sover.
- **Gamle og unøyaktige steder teller ikke.** Settes en app på vent, tar iPhone vare på stedene og sender dem etterpå. Det er for sent for en som løper. Er feilen over 50 meter, er det ikke GPS-en som svarer.
- **Lyden** er merket som avspilling. Den høres med telefonen låst og bryteren på lydløs, og musikk dempes bare litt. Derfor har appen bakgrunnstypen `audio` ved siden av `location`.
- **Ristingen prøves på to måter**, for Apple sier ikke om noen av dem virker med telefonen låst. De første seks gangene rister appen selv. De siste seks kommer det et varsel med en lyd som ikke høres. Løperen sier hva som ble merket.
- **iPhone sier ikke om skjermen er av.** Appen ser at telefonen er låst på at filene blir låst. Det krever kode på låseskjermen.
- **Blir appen borte**, vet den ikke hvorfor. Da er svaret «Vet ikke ennå», og krasjrapporten ligger i App Store Connect.

Appen har ingen kode som bruker nettet, og stedet skrives aldri ned.

| Fil | Hva |
|---|---|
| `Maaling/Regning/` | Utregningen, uten noe fra Apple. Prøves på Linux: `swift test --package-path apple/Maaling` |
| `Maaling/App/` | Skjermene, GPS-en, lyden og ristingen |
| `Maaling/Maaling.xcodeproj` | Skrevet for hånd. Mappene er med hele, så en ny fil blir med av seg selv |
| `Maaling/prov.sh` | Prøver appen i simulator og tar bilder av alle skjermene, også med stor skrift og mørkt utseende |
| `Maaling/pakke.sh`, `Maaling/send.sh` | Bygger pakken uten signatur, og signerer og sender den |

`.github/workflows/apple.yml` prøver alt ved hver endring, på iOS 26 og 27. **Simulatoren kan ikke vise** om en ekte iPhone setter appen på vent, om den rister, om noen hører den, eller hvor mye strøm som går med. Det er derfor vi trenger noen med iPhone.

## Reglene for løpet
Pakken `Regler/` sier når en post er tatt, og hvor på kartet løperen er. Reglene er ren Swift uten noe fra Apple, så de kan prøves på Linux:

```
swift test --package-path apple/Regler
```

`.github/workflows/regler.yml` gjør det ved hver endring. Alle løpene i `felles/fasit/` må gi de riktige svarene.

Filene og navnene er de samme som i `android/regler/`, og `les-meg.md` der forklarer hvordan en app bruker dem. Endres den ene, må den andre endres også.

**Dette er annerledes i Swift**
- `Regler`, `Sted` og `Tilstand` leses rett fra JSON med `JSONDecoder`. `Tilstand` har samme form som på nettsiden.
- `Loype(…)` og `Plass(…)` gir `nil` når løypa ikke kan brukes.
- `Postlop` er en `struct`. Ha den ett sted, ellers får du to løp.
- Tider er alltid `Int64`. På mange klokker har `Int` bare 32 biter, og det er for lite til millisekunder siden 1970.
- `horizontalAccuracy` kan sendes rett inn. Er den under 0, vet ikke telefonen hvor den er, og målingen brukes ikke.
