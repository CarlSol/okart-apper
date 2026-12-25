# Fasiten

Alle appene avgjør selv når en post er tatt. Reglene er skrevet i hvert sitt språk, men de må svare likt. Fasiten er 122 korte løp med GPS-punkter og riktige svar, og 14 løp der løperen også trykker på knapper. **Alle steder er oppdiktet.**

Filene lages et annet sted og kopieres hit. Ikke endre dem her.

## `fasit.json`
`lop` er løpene uten knapper, og `medtrykk` er de med. Hvert løp har:

| Felt | Hva |
|---|---|
| `navn` | Hva løpet prøver |
| `loype.rekke` | 1 når postene skal tas i rekkefølge, 0 når løperen velger selv |
| `loype.p` | Stedene: `[slag, kode, x, y]`. Slag er 0 for start, 1 for post og 2 for mål. x og y er desimeter, og y går nedover |
| `r` | Tallene i reglene, se under |
| `punkter` | GPS-en: `[ms, x, y, feil]`. Løpet starter på 0 ms. Feilen er meter, slik telefonen eller klokka melder den |
| `trykk` | `[ms, hva, i]`. «knapp» er «Jeg er ved posten», og «hopp» er «Hopp over posten». Et trykk skjer før den første målingen på samme tid eller senere |
| `svar` | Det appen skal si: `[ms, hva, i]`. i er plassen i `p` |

Svarene er `post` (tatt), `mål`, `annen` (løperen er ved en post som ikke er den neste) og `hull` (GPS-en har vært borte; i er -1). Appen må gi de samme svarene, i samme rekkefølge og til samme tid. Løp der svaret henger på noen centimeter, er ikke med, for klokker regner med færre siffer enn telefoner.

## `regler.json`
De samme tallene står i hver pakke, og appen skal bruke dem som står der.

| Tall | Hva |
|---|---|
| `ring`, `vid` | Ringen rundt posten i meter, og hvor stor den kan bli når GPS-en er dårlig |
| `bra`, `darlig` | Feil i meter. Opp til `bra` er ringen vanlig, og fra `darlig` er den størst |
| `grov` | Målinger med større feil enn dette brukes ikke |
| `inner`, `kort` | Så nær posten (del av ringen) holder det å være i `kort` sekunder |
| `lenge` | Sekunder i ringen når løperen aldri var så nær |
| `minst` | Ringen blir aldri mindre enn dette, i meter |
| `fart`, `slark` | Meter i sekundet, og meter. Et punkt lenger unna enn dette er en feilmåling |
| `uten` | Ganger ringen. Så nær må løperen ha vært også om vi ser bort fra hvilken som helst enkelt måling |
| `hopp` | Sekunder et nytt sted må holde seg før vi tror på det |
| `hull` | Sekunder uten målinger før vi ikke lenger vet hvor løperen gikk |
| `vindu` | Sekunder bakover vi ser på |
| `ute` | Ganger ringen. Så langt unna må løperen før appen kan si fra om samme post igjen |

Seksten av løpene heter «andre tall: …» og har andre tall i `r` enn `regler.json`. De avslører en app som bruker sine egne tall i stedet for tallene i løypa.
