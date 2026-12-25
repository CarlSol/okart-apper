# Reglene i Kotlin

Når en post er tatt, og hvor på kartet løperen er. Ren Kotlin uten Android, så alt kan prøves på en vanlig PC:

```
gradle -p android/regler test
```

Du trenger Java 17 og Gradle 9. `.github/workflows/regler.yml` gjør det samme ved hver endring. Alle løpene i `felles/fasit/` må gi de riktige svarene.

| Fil | Hva |
|---|---|
| `Loype.kt` | Løypa og tallene i reglene, slik de står i pakken |
| `Plass.kt` | Fra GPS til meter på kartet |
| `Naer.kt` | Hvilke målinger vi tror på, og om løperen er ved en post |
| `Postlop.kt` | Ett løp: målinger og trykk inn, hendelser ut |

Swift-utgaven i `apple/Regler/` er bygget likt. Endres den ene, må den andre endres også.

## Slik bruker appen reglene
1. Legg `includeBuild("regler")` i `android/settings.gradle.kts` og `implementation("no.stromberg.okart:regler")` i appen.
2. `Loype.fra(…)` og `Plass.fra(…)` leser tallene i pakken. Svarer en av dem `null`, kan løypa ikke brukes.
3. `Postlop(loype)`, og `begynn(tid)` når løperen trykker Start.
4. For hver måling: `maaling(plass.maaling(lon, lat, feil, tid))`. Svaret er det som skjedde. Send også dårlige målinger, og høyst én i sekundet. Legg `nye` i sporet.
5. Før «Jeg er ved posten»: spør `tviler(…)`. Er svaret noe annet enn `NEI`, må løperen bekrefte. Så `knapp(…)`.
6. Lagre `tilstand` hver gang noe skjer. Stopper appen, fortsetter løpet med `Postlop(loype, tilstand)`.

**Pass på**
- Tiden må gå videre når appen starter på nytt. Bruk tiden målingen ble tatt, ikke da den kom fram.
- Alt må kalles fra samme tråd.
- `knapp()` svarer `null` når posten ikke kan tas nå. Det skjer når GPS-en tok den like før trykket kom fram, og da skal ingenting si fra.
- Tiden appen var stoppet, blir ikke et hull i `tilstand`. Reglene vet ikke om den.
