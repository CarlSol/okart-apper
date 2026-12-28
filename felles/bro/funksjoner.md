# Hva som virker i appen, uten nett og med skjermen av

Dette er fasiten for hovedappen på Android og iPhone. **Alt som hører til O-kart, vises i appen.** Prøven i emulator leser tabellen, åpner hver adresse, og blir rød når noe åpnes i nettleseren. Kommer det en ny side, skal den inn her.

- **Uten nett:** «ja» betyr at siden og kartet ligger på telefonen etter at kartet er åpnet én gang med nett. «Etter første gang» betyr at også selve siden må ha vært åpnet med nett.
- **Skjerm av:** «ja» betyr at det går videre med telefonen låst i lomma, og når siden er lukket. «Ikke aktuelt» er noe en bare gjør mens en ser på skjermen.

| Funksjon | Adresse | I appen | Uten nett | Skjerm av |
|---|---|---|---|---|
| Kartlisten | `/` | ja | ja | ikke aktuelt |
| Se kartet og løypene | `/vis` | ja | ja | ikke aktuelt |
| Løp uten postskjermer | `/vis` | ja | ja | ja |
| Løp med postskjermer (bare kartet) | `/vis` | ja | ja | ikke aktuelt |
| «Samle inn»: logge sti, «gå rundt» og «Husk hvor vi har vært» | `/vis?k=1#samle` | ja | ja | ja (1) |
| Stein-modus og «Noe er feil her» | `/vis?k=1#samle` | ja | ja | ikke aktuelt (2) |
| Ruter: spille av et løp, åpne spor fra fil | `/ruter` | ja | ja | ikke aktuelt |
| Lage og endre løyper | `/loyper` | ja | etter første gang | ikke aktuelt |
| Tegneprogrammet | `/rediger` | ja | etter første gang | ikke aktuelt |
| Skrive ut, lagre PDF og `.omap` | `/skriv-ut` | ja | etter første gang | ikke aktuelt |
| Lage nytt kart, og tegne det på nytt | `/nytt` | ja | nei, kartdataene hentes | nei (3) |
| Klubbens eget kart | `/klubbkart` | ja | nei | ikke aktuelt |
| Hvem har adgang | `/styring` | ja | nei | ikke aktuelt |
| Gi tilbakemelding | `/melding` | ja | nei | ikke aktuelt |
| Logge inn med kode på e-post | `/inn` | ja | nei | ikke aktuelt |
| Logge inn med Google og Microsoft | `/inn/google` | nei (4) | nei | ikke aktuelt |
| Min konto | `/konto` | ja | nei | ikke aktuelt |
| Trygg trening, telefonen til barnet (bare i prøveutgaven) | `/trygg/barn` | ja | ja | ja |
| Siste endringer | `/endringer` | ja | ja | ikke aktuelt |
| Brukermanual | `/manual` | ja | ja | ikke aktuelt |
| Personvern | `/personvern` | ja | etter første gang | ikke aktuelt |
| Vilkår | `/vilkar` | ja | etter første gang | ikke aktuelt |
| Lenker ut av O-kart, som Datatilsynet | | nei, nettleseren | | |

1. Appen tar opp sporet. Stiene og rutene kommer på kartet når nettsiden bruker `logg`, se `bro.md`. Til da stopper loggingen når skjermen slukkes.
2. Å merke en ting krever et trykk på skjermen. Sporet mellom merkene går videre med skjermen av.
3. Kartet tegnes i nettvisningen. Den kan stå stille når skjermen er av, og går videre når den slås på.
4. Google slipper ikke innlogging inn i apper. Den må skje i nettleseren og komme tilbake med en engangskode, og det trenger ny kode på tjeneren. Til da viser appen til koden på e-post.
