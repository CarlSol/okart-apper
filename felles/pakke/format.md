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

## Stier og farlige steder: «Finn start eller mål»
**Forslag, ikke i bruk ennå.** To felt som bare er med i filen til klokker. Begge må være med for at klokka skal foreslå en vei. Mangler de, viser den bare retningen og luftlinja, så eldre pakker virker som før.

Klokka finner den korteste veien langs stiene. Fra løperen til stien, og fra stien til målet, går den rett, og bare over frie ruter. Den sier alltid «etter kartet», og «Vis veien tilbake» i løperens eget spor står ved siden av.

### `sti`
| Felt | Hva |
|---|---|
| `k` | Kryss og ender: `[x, y, x, y, …]` i desimeter. Høyst 150 steder |
| `e` | Stiene mellom dem: `[[fra, til, x, y, x, y, …], …]`. `fra` og `til` er nummer i `k`, der det første er 0. Tallene etter er punktene på veien, i desimeter. Høyst 250 stier og 1000 punkter til sammen |

- Bare stier og veier det er lov og trygt å gå på: ikke motorvei, jernbane, stier som er merket som usikre, eller stier som er spørsmål i «Sjekk». Heller ikke stier i forbudte områder eller over vann uten bro.
- Linjene er forenklet, men aldri mer enn 5 meter fra stien på kartet.
- Er det flere enn det er plass til, tas de som ligger lengst fra løypa, bort først. Blindveier under 30 meter er ikke med.

### `fare`
| Felt | Hva |
|---|---|
| `c` | Hvor stor en rute er, i desimeter. 100 eller mer |
| `x`, `y` | Hjørnet øverst til venstre, i desimeter |
| `b`, `h` | Hvor mange ruter det er bortover og nedover. Høyst 40 000 til sammen: er området større, blir `c` større |
| `r` | Rad for rad, 24 ruter i hvert tall. Hver rad begynner på et nytt tall. Ruten lengst til venstre er den minste biten. 1 er sperret |

- En rute er sperret når noe av dette er i den eller nærmere enn 5 meter: vann, myr en ikke kan gå over, stup og skrenter som ikke er sjekket, bygninger og hager, gjerder en ikke kan passere, dyrket mark, vei det er farlig å krysse, jernbane, og forbudte områder.
- **Er kartet usikkert, er ruten sperret.** Alt utenfor rutenettet er også sperret.
- En sti kan gå gjennom sperrede ruter, for eksempel på en bro. Bare det klokka selv trekker rett fram, må være over frie ruter.

Plassen er et anslag og ikke målt: `sti` 8–12 kB og `fare` rundt 15 kB for 2 × 2 km, og rundt 20 kB minne til sammen på klokka.

## `prove.okk`
Prøveskogen: en pakke til Garmin med kart, laget for å prøve appene. **Kartet er ikke til å løpe etter.** Terreng, stier, hus og bekker er åpne kartdata. Skog, jorder, vann og forbudte områder er oppdiktet.

Kartdata: © Kartverket (CC BY 4.0), © OpenStreetMap-bidragsytere (ODbL 1.0), © NVE (NLOD) og © Statens vegvesen (NLOD). Bearbeidet. Laget med O-map maker av Sondre Strømberg.
