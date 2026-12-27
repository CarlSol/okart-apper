# O-kart, apper for telefon og klokke

O-kart lager orienteringskart i nettleseren, gratis og for barneidrett. Her ligger appene som trengs når skjermen skal være av: de følger løperen, piper og vibrerer når en post er funnet.

Ingenting om løperen eller løpet blir sendt fra appene. Unntaket er Trygg trening, der en trener og foresatte kan se hvor et barn er mens en trening går. Den er av til tjeneren slår den på, og foresatte må ha sagt ja. Se `felles/trygg/les-meg.md`.

| Mappe | Hva |
|---|---|
| `android/` | Android-appen i `okart/`, og en måleapp som sjekker om telefonen lar en app gå en time med skjermen av. Reglene for når en post er tatt, ligger i `regler/` |
| `apple/` | iPhone-appen i `Okart/`, og en måleapp, som på Android. Reglene for når en post er tatt, ligger i `Regler/`. Klokkeappen for Apple Watch ligger i `Klokke/` |
| `garmin/` | Garmin-klokker. Reglene for når en post er tatt, er skrevet, men ikke kompilert. Resten kommer |
| `felles/` | Det alle appene deler: fasiten de må svare likt med, broen til nettsiden (`bro/bro.md`), formatet på løypa, lydene, ordene og oppdiktede GPS-spor |
| `skript/` | Vakten, som hindrer at noe privat havner her |

## Komme i gang
Slå på vakten én gang etter at du har hentet prosjektet. Da ser den over alt før hver commit:

```
git config core.hooksPath .githooks
```

Alt bygges og prøves på GitHub. Se `android/les-meg.md` og `apple/les-meg.md` for måleappene.

## Skal du bidra?
- Bruk GitHubs anonyme e-postadresse i commits. Vakten stopper andre.
- Legg aldri inn kart fra klubber, ekte GPS-spor, navn på barn, nøkler eller passord.
- Skriv kommentarer og tekst på enkel norsk.

## Lisens
Apache 2.0, se `LICENSE`. Du kan bruke og endre koden, også i egne apper, men teksten i `NOTICE` må følge med. Du får ikke bruke navnet O-kart.
