# Android

Først kommer måleappen, «O-kart måling». Den svarer på ett spørsmål: **lar telefonen en app følge GPS-en, pipe og riste i en hel time med skjermen av og telefonen i lomma?** Resten av appen bygger på svaret.

Selve appen ligger i `okart/`. Se `okart/les-meg.md`.

## Slik måler du på din egen telefon
Oppskriften er skrevet for Google Pixel med Android 17. Ordene kan være litt andre på din telefon.

**Installere**
1. Åpne prosjektet på GitHub i nettleseren på telefonen. Trykk «Releases», og så `okart-maaling.apk` under den nyeste «O-kart måling».
2. Trykk på filen når den er lastet ned. Spør telefonen om nettleseren får installere apper, trykker du «Innstillinger», slår på «Tillat fra denne kilden» og går tilbake.
3. Trykk «Installer». Sier Play Protect at den ikke kjenner appen, velger du «Flere detaljer» og «Installer likevel».
4. Har du en eldre måleapp fra før, må du slette den først.
5. Får du ikke lov, kan «Avansert beskyttelse» være på. Den stopper alle apper utenfor Google Play. Slå den av mens du måler, og på igjen etterpå.

**Måle**
1. Lad telefonen, og ta ut laderen. Gå ut.
2. Åpne «O-kart måling». Trykk «Prøv signalet», og skru opp lyden med knappen på siden til du hører det godt.
3. Trykk «Start måling». Velg «Nøyaktig» og «Når appen er i bruk», og si ja til varsler.
4. Vent til du hører ett langt pip. Slå av skjermen, og legg telefonen i lomma.
5. Gå en tur i en time. Hvert femte minutt piper og rister telefonen to ganger. Tell gangene. Det skal bli 12.
6. Når du hører fire pip oppover, åpner du appen og svarer på to spørsmål. Så står svaret øverst.
7. Trykk «Del rapporten». Stedet er ikke med.

Når du er ferdig: slett appen, og slå av «Tillat fra denne kilden» igjen.

**Svaret gjelder bare den telefonen.** Pixel følger Googles egne regler og stopper sjelden apper. Samsung, Xiaomi og flere har egne regler, og må måles hver for seg.

## Slik er målingen laget
- **Tjenesten** går i egen prosess, som løpet i den ekte appen skal. Den skriver én linje i sekundet. Mangler det linjer, sto appen stille.
- **GPS-en** følges to ganger: punktene, og det satellittene sier. Da ser vi forskjell på at telefonen slo av GPS-en, og at mottaket var dårlig. Bare det første er telefonens skyld.
- **Det samme stedet om igjen teller ikke.** Ligger telefonen i ro i dyp hvile, kan Android slå av GPS-en og sende det gamle stedet som om det var nytt.
- **Lyden** er spilt når alle prøvene i den er gått ut, og Android ga lov. Om noen hørte den, må du si.
- **En nettside** ligger i appen samtidig, og får de samme punktene på to måter. Prosessen den går i, holdes i gang av tjenesten. Stopper siden likevel, er det nettvisningen som gjør det.
- **Er målingen for dårlig**, sier appen «Vet ikke ennå», ikke ja eller nei. Det skjer når telefonen lader, skjermen er på eller du sitter inne.

Loggen kan hentes med kabel: `adb pull /sdcard/Android/data/no.stromberg.okart.maaling/files`. Den har tider og avstander, men aldri stedet.

## Bygging og prøver
| Fil | Hva |
|---|---|
| `gradle.properties` | Navnet og den faste id-en til appen. Byggingen henter dem herfra |
| `app/src/maal/` | Måleappen |
| `app/src/testMaal/` | Prøver av utregningen, med oppdiktede logger |
| `prov/emulator.sh`, `prov/maal.mjs` | Starter en emulator og gjør en hel måling utenfra: trykker, slår av skjermen og leser svaret |

`.github/workflows/android.yml` kjører alt på Android 14, 16, 17 og 17 QPR2, med og uten dyp hvile. En endring gir en måling på ti minutter. «Run workflow» gir en hel time.
