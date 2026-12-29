# De verste tilfellene

Hver ny utgave av klokkeappen skal gjennom hele lista før noen får den. Alt i «Node» er bare vår egen kode, og kan kjøres hvor som helst. Garmins simulator skal bare være på en PC der noen har godtatt avtalen med Garmin.

**Ett tilfelle er grønt bare når det er kjørt ferdig på akkurat den utgaven.** Stanser det underveis, er det «ikke prøvd».

## I Node: `node --test garmin/prov/*.test.mjs`
| Tilfelle | Prøve |
|---|---|
| Reglene for postene mot fasiten | `regler.test.mjs` |
| Lange og korte hull i GPS-sporet, tilfeldig plassert | `verste.test.mjs` |
| 60 poster i postplukk, tatt i omvendt og tilfeldig rekkefølge | `verste.test.mjs` |
| 60 poster på 120 x 80 m | `verste.test.mjs`, `regler.test.mjs` |
| Største løype: 60 poster og 200 knekkpunkter leses, og utsnittene regnes ut | `grense.test.mjs` |
| Tilbake i sporet etter 5 til 60 km: i sporet, langt fra sporet, og egen vei | `fotspor.test.mjs` |
| Søk etter vei i det største stinettet, og riktig svar | `sti.test.mjs` |
| Hver klokkes grense for hvor mye den kan regne i ett drag | `grense.mjs`, brukes i alle over. `bygg.mjs` stopper hvis Garmins egne filer sier noe annet |

Prøvene teller steg og ganger med det simulatoren viste at et steg koster. Er noe nær grensen, må det også måles i simulatoren.

## I simulatoren: det Node ikke kan svare på
| Tilfelle | Klokker | Hvorfor |
|---|---|---|
| Største løype og 60 poster i et tett felt, alle sidene, dobbelt arbeid | 255S og 265 | Tegningen er Garmins, og teller med i grensen |
| Tilbake i sporet på 11 og 22 km, dobbelt arbeid | 255S | Den ekte grensen, på klokka som tåler minst |
| Ett helt løp til mål, og turen lagret | 255S og 965 | Knapper, lagring og turfilen |
| Alle hovedskjermene | Én for hver skjermstørrelse: 255S, 255, 265S, 265, 965 | Om teksten får plass |
| Den ferdige filen åpnes | Alle 13 | At filen virker |

Er bare reglene endret, holder det med 255S og de ferdige filene. Er bare tekst endret, holder det med skjermene og filene.

I prøveutgaven står tiden stille når PC-en henger, så et løp gir samme svar på en travel PC.

## Neste skritt for å bruke simulatoren mindre
1. `Klokke.mc` i Node: hele løpet, knappene og menyene uten skjerm. Da kan hele løp og «appen lukkes midt i løpet» prøves på sekunder.
2. `Skjerm.mc` og `Kart.mc` i Node med en liksom-skjerm som teller tegningene. Da ser vi også om kartet er for tungt, før simulatoren er i bruk.
