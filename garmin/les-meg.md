# Garmin

Klokkeappen til O-kart: hent en løype med fire sifre, løp den uten postskjermer, og få varsel ved hver post. Tidligere utgaver er prøvd på ekte Forerunner 265 og 965. Lista over det hver ny utgave skal gjennom, står i `prov/verste.md`. Den ligger ikke i butikken.

Den er laget for Forerunner 965 og 265. Den bygges også for 165, 255, 265S, 570, 955 og 970. Klokker med 128 KiB til appen, som Forerunner 55 og 245, får den ikke ennå.

## Slik brukes den
1. Klokka viser fire sifre. Løperen skriver dem på løypesiden på telefonen, og løypa og kartet kommer over.
2. «Se deg for» sier hva som er farlig, om kartet er synfart, og hvem som har laget det. Etterpå trengs verken telefon eller dekning.
3. Start begynner løpet når GPS-en er klar. Opp og ned bytter mellom strekket, posten, hele løypa, den neste posten og tre sider med tall.
4. Klokka rister og piper ved riktig post, ved feil post, i mål og når GPS-en er borte, også når skjermen er av. Varselet ved riktig post er ferdig innen 15 meter, og kommer én gang til bare når løperen fortsatt står der.
5. Start under løpet gir «Jeg er ved posten», «Se på kartet», «Her er jeg», «Vis veien tilbake», «Finn start eller mål», «Hopp over posten» og «Avslutt». Trykk på skjermen gjør ingenting under løpet, unntatt i «Se på kartet». Back avslutter aldri. Rett etter «Jeg er ved posten» står også «Angre». Resultatet viser hvilke poster som er tatt med knappen, og hvor langt unna klokka mente løperen var når det var over 60 meter. Runden i Garmin-filen har feltet `med_knapp`.
6. Etterpå kommer tid per strekk, og turen kan lagres som en løpeøkt med én runde per post.

### Varslene
Mønstrene står i `felles/lyd/varsler.md`. De er kraftige som standard. Under «Innstillinger» kan løperen velge rolige varsler, og «Prøv lydene» spiller seks toner etter hverandre, så hun kan velge den hun hører best. «Prøv ristingen» gjør det samme med fire mønstre for riktig post. «Kjenn varslene» gir hvert varsel med både lyd og risting.

**Ingen app kan lage lyd eller riste når det er slått av i klokka.** Appen sier fra før start når lyd eller vibrasjon er av, og når «Ikke forstyrr» er på.

### Sidene under løpet
Opp og ned blar. Hver side har fem tall: ett stort øverst, og fire under.

| Side | Hva den viser |
|---|---|
| Løp | Tid, kilometer, minutter per kilometer nå, puls med pulssone, og meter til posten |
| Strekk | Tiden på strekket, forrige strekk, anslått måltid, minutter per kilometer på strekket, og hvor mange strekk som er igjen |
| Klokke | Klokkeslett, batteri, stigning, høyde over havet og snittpuls |
| Kart | Strekket, posten eller hele løypa |

- **Vet ikke klokka tallet, står det en strek**, aldri 0. Farten blir en strek når løperen står stille. Anslått måltid kommer når to poster er tatt.
- **Meter til posten vises bare når «Her er jeg» er lov** (`her`). Resultatet sier at løperen så dem. Ellers står det hvilken post det er, og hvor mange det er i alt.
- Pulssonen står som tall, som farge, og som en spiss på buen øverst. Sonene er de løperen har på klokka. Pulsen vises bare, og sendes ikke noe sted.

Reglene står i `felles/tider/les-meg.md`. Under «Innstillinger», «Sider under løpet», velger løperen hvilke sider hun vil ha.

### Se på kartet
Hold inne Opp, eller velg «Se på kartet». Tegnene i kanten viser hva knappene gjør.

| Knapp | Hva den gjør |
|---|---|
| Opp og Ned | Større og mindre |
| Start | Bytter: zoom, så opp og ned, så sidelengs. Da flytter Opp og Ned kartet |
| Back | Ut igjen |
| Fingeren | Drar kartet. Tegnene i kanten kan også trykkes på |

Løpet, varslene og GPS-en går som før. Kartet viser ikke hvor løperen er, for det er «Her er jeg» til for. Derfra virker Opp og Ned også som zoom, og da er løperen med på kartet. Rører ingen klokka på halvannet minutt, kommer strekket tilbake.

### Vis veien tilbake
Klokka viser den samme veien tilbake som løperen kom: til siste post, til det stedet hun sist var ved streken, eller til start. Pila viser hvilken vei, og tallene hvor langt det er i sporet og i luftlinje. Start bytter mellom pila og kartet, og klokka husker valget. På kartet er sporet en rød stripe, og løperen en blå prikk med en spiss som viser hvor hun er på vei. Opp og Ned er større og mindre, og fingeren flytter kartet. Back gir valgene: kortere vei, flytt kartet, slutt, og menyen for løpet. Klokka rister når hun går feil vei, igjen når hun har snudd, og når hun er framme.

- Den virker uten nett og telefon, og også etter løpet: fra «Lagre turen», og fra menyen til neste løp begynner eller det er gått et døgn.
- **Klokka tar aldri en snarvei av seg selv.** To deler av sporet kan ligge tett på kartet med et stup mellom. Den viser bare det løperen selv har gått.
- Har løperen gått inn i en blindvei eller i ring, står det «Back: Kortere vei» når hun er der hun har vært før. Da spør klokka om hun vil hoppe over runden, og ber henne se på kartet først.
- Har GPS-en vært borte, sier klokka «Klokka vet ikke veien her». Da er det prikker på kartet, og løperen må se seg for selv.
- Klokka vet ikke hvor stup, vann og private tomter er. De er tegnet på kartet, men pakken har dem ikke som steder. Løperen får beskjed om å se opp for dem.
- Resultatet viser at løperen fikk hjelp.

### Finn start eller mål
For den som bryter, og vil slippe den lange veien tilbake i sporet. Klokka viser retningen og luftlinja, som prikker på kartet, og sporet i blått. **Luftlinja er ikke en vei.** Klokka vet ikke hvor stup og vann er, så løperen velger veien selv.

Har løypa stier (`veier: 2` i `felles/pakke/format.md`), leter klokka etter den korteste veien på dem. Da kan løperen velge mellom «Stien på kartet», «Samme vei tilbake» og «Bare luftlinja», med meter ved hvert valg. Den korteste står øverst. Er sporet høyst en femdel lengre enn stien, står det først, for der har løperen alt gått. Luftlinja står alltid sist. Stien er en rød strek, og klokka sier fra når løperen er utenfor den. Veien er etter kartet, og kartet kan ta feil. Klokka foreslår aldri å gå rett over noe som er sperret for å komme til en sti.

Den som lager løypa, kan slå av «Se på kartet» og «Her er jeg» (`se` og `her` i `felles/pakke/format.md`). «Vis veien tilbake» kan aldri slås av.

Stopper appen midt i løpet, går det videre når den åpnes igjen. Er det gått mer enn seks timer, vises resultatet.

## Filene
| Fil | Hva |
|---|---|
| `source/Postlop.mc`, `Pakke.mc`, `Plass.mc` | Reglene, løypa og fra GPS til kart. Prøves også uten Garmins program |
| `source/Fotspor.mc` | Der løperen har gått, og veien tilbake. Prøves også uten Garmins program |
| `source/Tider.mc` | Tallene på tidssidene. Prøves også uten Garmins program |
| `source/Sti.mc` | Den korteste veien på stiene. Prøves også uten Garmins program |
| `source/Postvarsel.mc` | Når varselet ved en post skal slutte. Prøves også uten Garmins program |
| `source/Klokke.mc` | Hele appen uten skjermen: hva knappene gjør, hentingen og løpet |
| `source/Skjerm.mc`, `Skrift.mc`, `Kart.mc`, `Utsnitt.mc` | Det skjermen viser, og hvilken del av kartet |
| `source/Lager.mc` | Det som ligger på klokka når appen er lukket |
| `source/Varsel.mc`, `Okt.mc`, `Taster.mc`, `Tid.mc` | Risting og pip, turen, knappene og klokkeslettet |
| `prove/`, `prove.jungle` | Prøveutgaven, med oppdiktet løper. Skal aldri i butikken |
| `test/`, `test.jungle` | Enhetsprøvene, med hele fasiten |
| `prov/tjener.mjs` | En O-kart-tjener på egen PC, til prøveutgaven |
| `prov/regler.test.mjs`, `fotspor.test.mjs`, `monkeyc.mjs`, `navn.mjs` | Reglene, veien tilbake og sperrene prøvd i Node |
| `bygg.mjs` | Bygger alt |

Appen ber om fem tillatelser: posisjon, nett gjennom telefonen, å lagre turen, å merke runder som er tatt med knappen, og brukerprofilen. Fra profilen leser den bare pulssonene. Posisjonen, sporet og tidene blir på klokka. Lagrer løperen turen, ligger den hos Garmin. Sporet til «Vis veien tilbake» blir liggende på klokka til neste løp, og aldri mer enn et døgn, også når løperen velger «Ikke lagre».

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
1. Start tjeneren: `node garmin/prov/tjener.mjs --fart 10`. Valgene står øverst i filen: feil post, GPS som blir borte, en løper som går seg bort og tilbake, sperrene, postplukk, 60 poster, posisjon fra simulatoren og en ekte O-kart-tjener på egen PC.
2. Start simulatoren (`connectiq` i SDK-en), og slå av «Use Device HTTPS Requirements» under Settings.
3. `node garmin/bygg.mjs fr965 --prove --kjor`
4. Velg «Hent løype», og åpne `http://127.0.0.1:9141/send` når klokka viser tallet.

Garmins egen tjener gjør om bilder til klokka, også i simulatoren, og den når ikke en tjener på egen PC. Prøveutgaven har derfor kartrutene bygd inn. **Henting av kartruter fra O-kart kan først prøves når tjeneren er ute.** Et annet PNG-bilde på samme størrelse kom fram på 0,7 sekunder, med 14 faste farger, og kunne lagres. WebP svarer Garmin 400 på.

## Verdt å vite om klokka
- Et bilde med fargetabell kan ikke dreies. Ruten tegnes derfor på et lite lerret først (`Kart.mc`).
- Kartet på klokka har 0,75 punkter per meter. «Se på kartet» går til 3 punkter per meter, omtrent som et kart i 1:4000. Større gir bare større prikker, ikke mer kart. Utenfor 150 meter fra løypa er det svart, for den delen er ikke med i pakken.
- Mens løperen flytter på kartet, er det to bilder i bildelageret (på Forerunner 965 rundt 400 kB hver av 3 MB): det gamle står til det nye er ferdig.
- Klokka stopper appen når noe regner for lenge på en gang (240 000 små steg). Kartet og numrene tegnes derfor litt om gangen, og en feil i kartet stopper aldri løpet.
- Et svar på 23 kB var for stort for klokka i simulatoren. 9 kB gikk bra. En løype er på 2–9 kB.
- Garmin svarer 200 uten bilde når den ikke når tjeneren.

## Prøve reglene
Uten noe fra Garmin:

```
node --test garmin/prov/regler.test.mjs garmin/prov/fotspor.test.mjs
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
- Om Garmin Connect viser «Med knappen» på runden. Feltet ligger i filen, men Garmin viser slike felt trolig bare for apper fra butikken.
- Hvilken av de fire ristingene som er sterkest, om lyden gjør ristingen svakere, og om et nytt mønster tar over for det som går eller må vente.
- Om kartet er leselig i sol.
- Hvor mye batteri den bruker.
