# GPS-spor til emulator og simulator

`lop.json` har to oppdiktede løp på prøveløypa i `felles/bro/bro.json` (`pakke` i `lop.start`). Løypa ligger til havs. Ingen ekte spor skal ligge her.

| Felt | Hva |
|---|---|
| `punkter` | `[ms, lengdegrad, breddegrad, feil i meter]`, ett i sekundet |
| `svar` | Det appen skal si, i rekkefølge: `[hva, i]`, som i fasiten |

Start løpet i appen først, og send så ett punkt i sekundet:

- Android: `adb emu geo fix <lengdegrad> <breddegrad>`
- iPhone: `xcrun simctl location booted set <breddegrad>,<lengdegrad>` (breddegraden først)

Emulatoren melder sin egen feil, ikke den i filen. Reglene selv prøves mot `felles/fasit/`, ikke her.
