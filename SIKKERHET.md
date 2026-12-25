# Sikkerhet

**Funnet noe som ikke skulle ligget her, eller en feil andre kan misbruke?** Ikke skriv om den i en åpen sak. Bruk «Report a vulnerability» under fanen «Security» på GitHub. Da ser bare vi den.

## Slik passer vi på
- `skript/vakt.mjs` ser over alt før hver commit og ved hver push, også gamle utgaver av filene. Den stopper nøkler, e-postadresser, telefonnumre, innloggingskoder, kart og steder i Norge.
- gitleaks leter etter nøkler i tillegg.
- Bilder, lyd og andre filer som ikke er tekst, må stå i `skript/vakt.json` med sjekksum. Da vet vi at noen har sett på dem.
- Alt vi henter til byggingen, er låst til en bestemt utgave.
- Nøklene til butikkene ligger aldri her.

## Hvis en nøkkel likevel kommer ut
Slutt å bruke den med en gang, og lag en ny. Det hjelper ikke å slette filen, for andre kan alt ha hentet den.
