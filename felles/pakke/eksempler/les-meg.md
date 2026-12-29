# Eksempelpakker med knekte streker og poeng

Pakkene er det en app med `"knekk": 1` får fra tjeneren. De er laget av `skript/lag-knekkpakker.mjs` på nettsiden, og har gått gjennom den samme kontrollen som ekte løyper. Kartet, løypene og stedet er oppdiktet. Stedet ligger til havs.

| Fil | Hva den prøver |
|---|---|
| `knekk-kart.okk`, `knekk-apple.okk` | Strekk 1 er knekt to ganger utenom et forbudt område, og står bare i `k`. Strekk 2 er rett. Strekk 3 er knekt gjennom et passeringssted, og står i `k` og `kl`. Strekk 4 er rett og går over et passeringssted, og står bare i `kl` |
| `poeng-kart.okk`, `poeng-apple.okk` | Postplukk med `po`: 20 poeng, 1 poeng (ikke satt) og 30 poeng |
| `poeng60-apple.okk` | Postplukk med 60 poster og poeng, 20 av dem på et felt på 64 x 48 meter. Laget av utgave 9 av nettsiden på det samme oppdiktede kartet. Utsnittet står i `utsnitt-60.json` |
| `utsnitt.json` | Det skjermen skal vise, regnet ut av nettsidens kode for hver av pakkene |

Hver linje i `utsnitt.json` er `[bredde, høyde, visning, post, x, y, vinkel, skala, bilde, [ruter]]`. Visning er 0 for strekket, 1 for posten og 2 for hele løypa. `x` og `y` er midten av skjermen i desimeter, vinkelen er i radianer, og skalaen er skjermpunkter per meter. `bilde` er nummeret i `b`, og `ruter` er kartrutene skjermen trenger.
