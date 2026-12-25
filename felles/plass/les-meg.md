# Fra GPS til plass på kartet

Appene slipper å regne med kartprojeksjoner. Hver løype har tolv tall, `g`, som gjør GPS om til plass i kartutsnittet:

| Tall | Hva |
|---|---|
| `g[0]`, `g[1]` | Lengde- og breddegraden vi regner fra, ganger ti millioner |
| `g[2]` til `g[6]` | x i desimeter: `g[2] + g[3]·o + g[4]·a + g[5]·o·a + g[6]·o·o` |
| `g[7]` til `g[11]` | y på samme måte. y går nedover |

`o` og `a` er tusendels grader øst og nord for stedet vi regner fra: `o = (lengdegrad · 10 000 000 − g[0]) / 10 000`.

Trekk fra med 64 biter. Med 32 biter bommer plassen med opptil 40 cm.

## `plass.json`
Tre oppdiktede utsnitt til havs, på 45, 65 og 71 grader nord og opptil 4 x 4 km. Hvert har `g` og `punkter`: `[lengdegrad, breddegrad, x, y]`, der x og y er meter. **Appen må treffe dem med under 10 cm feil.**

Svarene er regnet med full kartprojeksjon, ikke med formelen over. Formelen bommer med under 1 cm.

`node felles/plass/lag-plass.mjs` lager filen på nytt.
