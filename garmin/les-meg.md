# Garmin

Klokkeappen til O-kart: hent en løype med fire sifre, løp den uten postskjermer, og få varsel ved hver post. **Den er bare prøvd i Garmins simulator, ikke på en klokke og ikke i skogen.** Den ligger ikke i butikken.

Den er laget for Forerunner 965 og 265. Den bygges også for 165, 255, 265S, 570, 955 og 970. Klokker med 128 KiB til appen, som Forerunner 55 og 245, får den ikke ennå.

## Slik brukes den
1. Klokka viser fire sifre. Løperen skriver dem på løypesiden på telefonen, og løypa og kartet kommer over.
2. «Se deg for» sier hva som er farlig, om kartet er synfart, og hvem som har laget det. Etterpå trengs verken telefon eller dekning.
3. Start begynner løpet når GPS-en er klar. Opp og ned bytter mellom strekket, posten, hele løypa og bare tall.
4. Klokka rister og piper ved riktig post, ved feil post, i mål og når GPS-en er borte, også når skjermen er av.
5. Start under løpet gir «Jeg er ved posten», «Her er jeg», «Hopp over posten» og «Avslutt». Alle spør en gang til. Trykk på skjermen gjør ingenting under løpet, og Back avslutter aldri.
6. Etterpå kommer tid per strekk, og turen kan lagres som en løpeøkt med én runde per post.

Stopper appen midt i løpet, går det videre når den åpnes igjen. Er det gått mer enn seks timer, vises resultatet.

## Filene
| Fil | Hva |
|---|---|
| `source/Postlop.mc`, `Pakke.mc`, `Plass.mc` | Reglene, løypa og fra GPS til kart. Prøves også uten Garmins program |
| `source/Klokke.mc` | Hele appen uten skjermen: hva knappene gjør, hentingen og løpet |
| `source/Skjerm.mc`, `Skrift.mc`, `Kart.mc`, `Utsnitt.mc` | Det skjermen viser, og hvilken del av kartet |
| `source/Lager.mc` | Det som ligger på klokka når appen er lukket |
| `source/Varsel.mc`, `Okt.mc`, `Taster.mc`, `Tid.mc` | Risting og pip, turen, knappene og klokkeslettet |
| `prove/`, `prove.jungle` | Prøveutgaven, med oppdiktet løper. Skal aldri i butikken |
| `test/`, `test.jungle` | Enhetsprøvene, med hele fasiten |
| `prov/tjener.mjs` | En O-kart-tjener på egen PC, til prøveutgaven |
| `prov/regler.test.mjs`, `monkeyc.mjs`, `navn.mjs` | Reglene prøvd i Node |
| `bygg.mjs` | Bygger alt |

Appen ber om tre tillatelser: posisjon, nett gjennom telefonen, og å lagre turen. Posisjonen, sporet og tidene blir på klokka. Lagrer løperen turen, ligger den hos Garmin.

## Bygge
Du trenger Garmins SDK Manager med Connect IQ SDK og filene for klokkene, Java 11 eller nyere, Node 22 og en signeringsnøkkel. **Nøkkelen og Garmins program skal aldri inn i prosjektet.** Ta kopi av nøkkelen på to trygge steder: mister du den, kan appen aldri oppdateres.

```
OKART_NOKKEL=<stien til nøkkelen> node garmin/bygg.mjs fr965
```

Resten av valgene står øverst i `bygg.mjs`. Alt som lages, havner i `garmin/ut/`, som ikke er med i prosjektet.

## Legge den på en klokke
1. Bygg for riktig klokke: `fr965`, `fr265` eller `fr265s`.
2. Koble klokka til PC-en med USB-kabelen. Den kommer opp i Filutforsker som en egen enhet.
3. Kopier `okart-fr965.prg` til mappen `GARMIN/Apps` i minnet på klokka («Internal Storage»).
4. Koble fra. Appen ligger blant aktivitetene som «O-kart». Den oppdateres ved å kopiere en ny fil over den gamle.

## Prøve i simulatoren
1. Start tjeneren: `node garmin/prov/tjener.mjs --fart 10`. Valgene står øverst i filen: feil post, GPS som blir borte, postplukk, 60 poster, posisjon fra simulatoren og en ekte O-kart-tjener på egen PC.
2. Start simulatoren (`connectiq` i SDK-en), og slå av «Use Device HTTPS Requirements» under Settings.
3. `node garmin/bygg.mjs fr965 --prove --kjor`
4. Velg «Hent løype», og åpne `http://127.0.0.1:9141/send` når klokka viser tallet.

Garmins egen tjener gjør om bilder til klokka, også i simulatoren, og den når ikke en tjener på egen PC. Prøveutgaven har derfor kartrutene bygd inn. **Henting av kartruter fra O-kart kan først prøves når tjeneren er ute.** Et annet PNG-bilde på samme størrelse kom fram på 0,7 sekunder, med 14 faste farger, og kunne lagres. WebP svarer Garmin 400 på.

## Verdt å vite om klokka
- Et bilde med fargetabell kan ikke dreies. Ruten tegnes derfor på et lite lerret først (`Kart.mc`).
- Klokka stopper appen når noe regner for lenge på en gang (240 000 små steg). Kartet og numrene tegnes derfor litt om gangen, og en feil i kartet stopper aldri løpet.
- Et svar på 23 kB var for stort for klokka i simulatoren. 9 kB gikk bra. En løype er på 2–9 kB.
- Garmin svarer 200 uten bilde når den ikke når tjeneren.

## Prøve reglene
Uten noe fra Garmin:

```
node --test garmin/prov/regler.test.mjs
```

Med Garmins program, i simulatoren: `node garmin/bygg.mjs fr965 --test --kjor`. Alle 136 løpene i `felles/fasit/` må gi de riktige svarene begge steder.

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
Målt i simulatoren med løypa i `felles/pakke/prove.okk`. Kartet på skjermen ligger i klokkas eget bildelager, ikke i tallene her.

| Klokke | Appen får | Brukt på det meste |
|---|---|---|
| Forerunner 965 | 763 kB | 92 kB |
| Forerunner 265 | 763 kB | 104 kB |
| Forerunner 965 med 60 poster | 763 kB | 184 kB |

Tallene tar med den oppdiktede løperen i prøveutgaven, som bruker opptil 20 kB (mer på lange løp).

## Det vi ikke vet før den er prøvd på en klokke
- Hvor lang tid det tar å hente kartet, og om Garmins tjener lar de 14 fargene være i fred.
- Hvor god GPS-en er på armen i skogen. 8 meter for «god» og 18 for «brukbar» er gjetninger.
- Om ristingen kjennes i fart, og om kartet er leselig i sol.
- Hvor mye batteri den bruker.
