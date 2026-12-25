# iPhone og Apple Watch

Foreløpig er bare reglene her, i pakken `Regler/`: når en post er tatt, og hvor på kartet løperen er. De er ren Swift uten noe fra Apple, så de kan prøves på Linux:

```
swift test --package-path apple/Regler
```

`.github/workflows/regler.yml` gjør det ved hver endring. Alle løpene i `felles/fasit/` må gi de riktige svarene.

Filene og navnene er de samme som i `android/regler/`, og `les-meg.md` der forklarer hvordan en app bruker dem. Endres den ene, må den andre endres også.

**Dette er annerledes i Swift**
- `Regler`, `Sted` og `Tilstand` leses rett fra JSON med `JSONDecoder`. `Tilstand` har samme form som på nettsiden.
- `Loype(…)` og `Plass(…)` gir `nil` når løypa ikke kan brukes.
- `Postlop` er en `struct`. Ha den ett sted, ellers får du to løp.
- Tider er alltid `Int64`. På mange klokker har `Int` bare 32 biter, og det er for lite til millisekunder siden 1970.
- `horizontalAccuracy` kan sendes rett inn. Er den under 0, vet ikke telefonen hvor den er, og målingen brukes ikke.
