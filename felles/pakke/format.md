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

## `prove.okk`
Prøveskogen: en pakke til Garmin med kart, laget for å prøve appene. **Kartet er ikke til å løpe etter.** Terreng, stier, hus og bekker er åpne kartdata. Skog, jorder, vann og forbudte områder er oppdiktet.

Kartdata: © Kartverket (CC BY 4.0), © OpenStreetMap-bidragsytere (ODbL 1.0), © NVE (NLOD) og © Statens vegvesen (NLOD). Bearbeidet. Laget med O-map maker av Sondre Strømberg.
