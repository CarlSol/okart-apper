# Tidene på skjermen under løpet

Alle appene skal regne likt. Garmin-appen gjør det i `garmin/source/Tider.mc`, og eksemplene i `tider.json` skal gi de samme svarene overalt.

Tid er millisekunder fra start. Avstand er meter i luftlinje i utsnittet, om det ikke står noe annet. «Tatt» er tatt med GPS eller knapp. En post løperen har hoppet over, er ikke tatt.

| Navn | Regel | Vises når |
|---|---|---|
| `strekktid` | Nå minus tiden da forrige post ble tatt. Før første post: tiden fra start | alltid |
| `perPost` | Tiden da forrige post ble tatt, delt på hvor mange poster som er tatt | én post er tatt |
| `snitt` | Millisekunder per kilometer: tid delt på meter **løpt**. For hele løpet, for strekket og for det siste halve minuttet («nå») | 100 meter er løpt (25 for «nå») |
| `igjen` | Poster som verken er tatt eller hoppet over | alltid |
| `luftIgjen` | Luftlinjen langs strekkene fra forrige post til mål. Den **står stille på strekket**, for ellers røper den hvor løperen er | ikke i postplukk |
| `antatt` | Fart = tiden ved forrige post delt på luftlinjen dit. Svaret er det største av to: tiden ved forrige post + fart × `luftIgjen`, og nå + fart × luftlinjen fra neste post til mål. I postplukk brukes `perPost` for hver post som er igjen, og én til for turen inn til mål | to poster er tatt |
| `forsinket` | Tiden på det siste strekket minus det vanlige. Vanlig er den midterste farten i luftlinje på de andre strekkene. 0 når det er under 30 sekunder eller under en firedel mer enn vanlig | tre poster er tatt |

- **Knekte streker:** Går et strekk gjennom et passeringssted, står lengden i `kl` i pakken, og den brukes i stedet for luftlinjen. En knekk som bare går utenom noe, endrer ingenting. Eksemplene står i `tider-knekk.json`, og gjelder apper som sender `knekk: 1`.
- Antatt tid og klokkeslett rundes av til hele minutter, og det står «omtrent» foran.
- Meter løpt er summen av rette stykker på minst åtte meter mellom målinger som er til å stole på. Har GPS-en vært borte, telles den rette linjen over hullet. Garmin Connect kan derfor vise litt mer.
- Tiden går videre når appen har vært stoppet, for den regnes fra klokkeslettet løpet startet.
