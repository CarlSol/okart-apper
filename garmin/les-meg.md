# Garmin

**Koden er ikke kompilert, og ikke prøvd på en klokke.** Foreløpig er bare reglene skrevet: når en post er tatt, hvordan løypa leses, og hvor på kartet løperen er. Skjermene, GPS-en, varslene og kartet kommer etterpå.

Appen lages først for Forerunner 965 og 265. Reglene skal også få plass i de små klokkene med 128 KiB, som Forerunner 55 og 245.

| Fil | Hva |
|---|---|
| `source/Postlop.mc` | Når en post er tatt, og tiden på hvert strekk |
| `source/Pakke.mc` | Leser løypa fra telefonen, og sier fra om den ikke kan brukes |
| `source/Plass.mc` | Fra GPS til meter på kartet |
| `prov/regler.test.mjs` | Prøvene |
| `prov/monkeyc.mjs` | Kjører Monkey C-filene i Node |
| `prov/navn.mjs` | Slår opp navnene fra Garmin i lagrede sider |

## Prøve reglene
Du trenger bare Node 22, ikke noe fra Garmin:

```
node --test garmin/prov/regler.test.mjs
```

Alle løpene i `felles/fasit/` må gi de riktige svarene. De kjøres to ganger: med 32 biter i hvert tall med komma, som på klokka, og med 64. Prøvene tar også fem regler som fasiten ikke merker om blir borte.

`monkeyc.mjs` er strengere enn en klokke. Den stopper ved regning med `null`, deling på null, feil type og plasser utenfor en liste. Den kan bare den delen av språket vi bruker, og **den erstatter ikke Garmins eget program**.

## Slik bruker appen reglene
1. `Pakke.sjekk(d)` på det telefonen sendte. Bare `PAKKE_OK` kan brukes.
2. `new Postlop(new Pakke(d))`, og `begynn(0)` når løperen trykker Start.
3. For hver GPS-måling: `Plass.sted` og `Plass.feil`, og så `maaling(x, y, feil, tid)`. Svaret er det som skjedde. Send også målinger klokka kaller dårlige, men ikke målinger uten sted, og høyst én i sekundet.
4. Tiden er hele millisekunder fra start. Bruk en klokke som går videre når appen starter på nytt.
5. Lagre `tilstand()` hver gang noe skjer. Går appen ned, fortsetter løpet med `fortsett()`.

Svarer `Plass.feil` 8 meter for «god» og 18 for «brukbar», er det en gjetning. Garmin oppgir ikke feilen i meter, så den må måles i skogen.

## Minne
Regnet ut fra koden, ikke målt. Tallene kan bomme med det dobbelte til koden er kompilert.

| | Byte |
|---|---|
| Koden | 11 000 |
| Et løp med 10 poster | 3 300 |
| Et løp med 60 poster | 5 500 |
| Løypa slik telefonen sender den, vanligvis | 3 000–4 500 |
| Den samme med 60 poster og lange beskrivelser | 13 500 |

| Klokke | Appen får | Reglene bruker | Med 60 poster |
|---|---|---|---|
| Forerunner 965 og 265 | 786 432 | rundt 2 % | rundt 4 % |
| Forerunner 55 og 245 | 131 072 | rundt 14 % | rundt 23 % |

## Usikkert til koden er kompilert
- **`Math.sqrt`** står ikke på noen av sidene vi har lagret fra Garmin. De andre 22 navnene er funnet der.
- **Typene.** Garmins program kan være strengere enn oss, særlig med lister, `null` og det som står etter `instanceof`. Begynn med vanlig typesjekk, og skru den opp etterpå.
- **Hele tall i løypa.** Vi regner med at klokka leser dem som `Number`. Leser den to av tallene i `g` som `Float`, bommer plassen med opptil 40 cm.
- **Tiden.** Klokka stopper en app som regner for lenge på en gang. En måling tar under 7 000 små utregninger i fasiten og rundt 30 000 med 60 poster på en skolegård. Vi vet ikke hvor grensen går.

## Når appen skal bygges
Garmins program ligger ikke her, og heller ikke nøkkelen. De skal aldri inn i prosjektet.

1. Lag en gratis Garmin-konto, og les og godta vilkårene for utviklere. Du må være 18 år.
2. Last ned «SDK Manager» fra Garmin, og hent Connect IQ SDK og filene for Forerunner 965, 265, 255 og 55 med den.
3. Installer Java 11 eller nyere, og utvidelsen «Monkey C» i VS Code.
4. Lag en nøkkel til å signere med, og ta kopi av den på to trygge steder. Mister du den, kan appen aldri oppdateres.
5. Lag `manifest.xml` og `monkey.jungle`, bygg, og kjør fasiten i Garmins simulator før noe annet lages.
