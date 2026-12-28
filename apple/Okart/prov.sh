#!/bin/bash
# Prøver O-kart-appen i en simulator på en Mac hos GitHub: løper to løp med telefonen låst, prøver broen og låsen på den, uten nett og med en nettside som krasjer, og tar bilder av skjermene.
#   bash apple/Okart/prov.sh "iPhone 17e" ut
set -euo pipefail
cd "$(dirname "$0")"
MODELL="$1"; UT="$(mkdir -p "$2" && cd "$2" && pwd)"
RESULTATER="$RUNNER_TEMP/resultater"; BYGG="$RUNNER_TEMP/bygg"
mkdir -p "$UT/bilder" "$UT/logg" "$RESULTATER"
. ./simulator.sh
printf '### %s\n\n| | Krav |\n|---|---|\n' "$MODELL" > "$UT/resultat.md"
trap 'xcrun simctl shutdown "$SIM" || true; [ -z "${GITHUB_STEP_SUMMARY:-}" ] || cat "$UT/resultat.md" >> "$GITHUB_STEP_SUMMARY"' EXIT

echo "::group::Bygger"
xcodebuild build-for-testing -project Okart.xcodeproj -scheme Okart -destination "id=$SIM" -derivedDataPath "$BYGG" | xcbeautify --renderer github-actions
echo "::endgroup::"

KLASSE=SkjermProver
ro
prove test1ForsteGang "Telefonen spør om posisjon og varsler, og siden får svaret"
prove test2Broen "Alle kallene i broen svarer riktig"
prove test3Laasen "En ramme inni siden får ikke svar på broen"
skal "Appen avviste meldingen fra rammen" "grep -q 'avvist ramme' '$UT/logg/test3Laasen-appen.txt'"
prove test4FremmedeSteder "Et fremmed sted åpnes i nettleseren, og innlogging hos andre blir forklart"
prove test9Varselvalg "Siden åpner «Varsler ved postene», og et varsel kan prøves og stoppes"
skal "Varselet stoppet da løperen trykket" "grep -q -E 'signal mål spilt=1 .*slutt=(trykk|lukket)' '$UT/logg/test9Varselvalg-appen.txt'"
skal "Lydstyrken høres med en gang løperen velger" "grep -q -E 'signal post spilt=1 .*lyd=lav' '$UT/logg/test9Varselvalg-appen.txt' && grep -q -E 'signal mål .*lyd=hoyest risting=kraftig' '$UT/logg/test9Varselvalg-appen.txt'"
prove test5EtHeltLop "Et helt løp med telefonen låst"
echo "Signalene i løpet: $(signaler test5EtHeltLop)"
skal "Lydene ble spilt: start, feil post, tre poster og mål" "[ '$(signaler test5EtHeltLop)' = 'start feil post post post mål' ]"
skal "Alle postene ble tatt av GPS-en" "[ \$(grep -o '\"hvordan\":\"gps\"' '$UT/logg/test5EtHeltLop.json' | wc -l) = 4 ]"
skal "GPS-en hadde ingen hull" "grep -q '\"hull\":\[\]' '$UT/logg/test5EtHeltLop.json'"
# varer er lyden. sek er til appen har ryddet etter den, og det kan ta noen tideler til
skal "Varselet ved en post varer under tre sekunder, og høyst én gang til" "! grep -E '(signal|igjen) (post|feil) ' '$UT/logg/test5EtHeltLop-appen.txt' | grep -v -E 'varer=[0-2][.][0-9] sek=([0-2][.]|3[.][0-3])' && [ \$(grep -c -E 'igjen (post|feil) ' '$UT/logg/test5EtHeltLop-appen.txt') -le 4 ]"
skal "Appen gikk med skjermen låst" "[ \$(grep -c -E 'puls [a-z]+ 0 ' '$UT/logg/test5EtHeltLop-appen.txt') -ge 120 ]"
prove test6Stoppet "Appen stoppes midt i løpet, sier fra, og går videre når den åpnes"
skal "Alle postene ble tatt, og hullet står i resultatet" "[ \$(grep -o '\"hvordan\":\"gps\"' '$UT/logg/test6Stoppet.json' | wc -l) = 4 ] && ! grep -q '\"hull\":\[\]' '$UT/logg/test6Stoppet.json'"
prove test7DenEkteSiden "Innloggingen og forsiden åpner seg i appen"

prove test11Samle "Sporet i «Samle inn» går videre med telefonen låst, og etter at appen er stoppet"
skal "Sporet begynte igjen etter stoppen" "[ \$(grep -c -E '^[0-9]+ tur 1\$' '$UT/logg/test11Samle-appen.txt') = 2 ] && grep -q 'js samme tur' '$UT/logg/test11Samle-appen.txt'"
skal "Løpene og sporet blir ikke med i sikkerhetskopien" "grep -q 'uten kopi lop 1' '$UT/logg/test11Samle-appen.txt' && grep -q 'uten kopi tur 1' '$UT/logg/test11Samle-appen.txt' && ! grep -r 'uten kopi [a-z]* 0' '$UT/logg'"
prove test12Faner "En ny fane legges oppå, og appen spør før løperen går fra noe som ikke er lagret"

echo "::group::Nettsiden krasjer midt i et løp"
starte() { xcrun simctl launch --terminate-running-process "$SIM" "$ID" "$@" > /dev/null; }
gaa() { xcrun simctl location "$SIM" start --speed=2 --interval=1 65.1170,-27.4850 65.1170,-27.4950 65.1170,-27.4850; }
gaa
starte -nullstill -side '/vis?prove=1&hav=1' -js "$STARTKNAPP"
til 'js startet' 60 || true; sleep 3
pkill -9 -f 'com.apple.WebKit.WebContent' || echo "Fant ikke prosessen til nettsiden"
til 'nettsiden krasjet' 20 || true; sleep 8
bilde 22-etter-krasj; cp "$(krok)" "$UT/logg/krasj-appen.txt"
skal "Nettsiden krasjer, siden kommer tilbake, og løpet merker det ikke" "[ \$(grep -c 'følger 1' '$UT/logg/krasj-appen.txt') = 1 ] && ! grep -q 'følger 0' '$UT/logg/krasj-appen.txt' && sed -n '/nettsiden krasjet/,\$p' '$UT/logg/krasj-appen.txt' | grep -q 'side /vis'"
echo "::endgroup::"

echo "::group::Alle sidene i felles/bro/funksjoner.md"
# Fra en side som alt er åpen, slik løperen gjør det. Uten innlogging sender tjeneren noen av dem til /inn, og det skal også skje i appen
ADRESSER=$(python3 -c 'import re; a = re.findall(r"^\| [^|]+ \| `(/[^`]*)` \| ja", open("../../felles/bro/funksjoner.md", encoding="utf8").read(), re.M); print("\n".join(dict.fromkeys(["/ruter?k=1&l=2#lop=3"] + [x for x in a if x != "/trygg/barn"])))')
skal "Fasiten har alle sidene" "[ \$(wc -l <<< '$ADRESSER') -ge 16 ]"
IKKE=""
while read -r A; do
  FRA=/personvern; [ "$A" = "$FRA" ] && FRA=/vilkar
  starte -nullstill -side "$FRA" -js "setTimeout(() => { location.href = '$A'; }, 300); return 'videre'" < /dev/null
  for _ in $(seq 40); do [ "$(sed -n '/js videre/,$p' "$(krok)" 2> /dev/null | grep -c -E 'side /|uten nett| ut$')" -ge 1 ] && break; sleep 1; done
  BLE=$(sed -n '/js videre/,$p' "$(krok)" | grep -o -E 'side /[^ ]*|uten nett.*| ut$' | head -1); echo "$A ga $BLE"
  S=${A%%[?#]*}
  case "$A" in / | /inn | /konto | /endringer | /manual | /personvern | /vilkar) sleep 2; N=${A#/}; bilde "40-ekte-${N:-kartlisten}" ;; esac
  case "$BLE" in "side $S" | "side /inn") ;; *) IKKE="$IKKE $A" ;; esac
done <<< "$ADRESSER"
echo "Ikke i appen:$IKKE"
skal "Alle sidene våre åpnes i appen, og ingen i Safari" "[ -z '$IKKE' ]"
# «Skriv ut» på den ekte siden, med knappen løperen trykker på
starte -nullstill -utskrift -side /manual -js "const k = document.getElementById('skriv'); for (let i = 0; i < 100 && (!k || k.hidden); i++) await new Promise(ok => setTimeout(ok, 200)); if (!k || k.hidden) return 'ingen knapp'; let n = 0; addEventListener('afterprint', () => n++); k.click(); for (let i = 0; i < 300 && !n; i++) await new Promise(ok => setTimeout(ok, 200)); await new Promise(ok => setTimeout(ok, 3000)); return 'manualen ' + n"
til 'js ' 90 || true; grep -E 'utskrift|js ' "$(krok)" || true
skal "Manualen på den ekte siden kan skrives ut fra appen" "grep -q 'js manualen 1' \"\$(krok)\" && grep -q -E 'utskrift papir=210[.]0x297[.]0 .* sider=[0-9]{2}' \"\$(krok)\""
echo "::endgroup::"

echo "::group::Utskrift og nedlasting"
ARKET="const s = document.createElement('style'); s.textContent = '@page a4s{size:210mm 297mm;margin:0}.ark{page:a4s;width:210mm;height:297mm;padding:10mm;box-sizing:border-box;break-after:page}.ark:last-child{break-after:auto}.ark i{display:block;width:180mm;height:250mm;background:#000}@media print{body{margin:0;padding:0;background:#fff}main{display:none}.ark i{print-color-adjust:exact;-webkit-print-color-adjust:exact}}'; document.head.append(s); const ark = [1, 2, 3].map(() => { const a = document.createElement('section'); a.className = 'ark a4s'; a.append(document.createElement('i')); document.body.append(a); return a; }); let n = 0; addEventListener('afterprint', () => { n++; ark.forEach(a => a.remove()); }); print(); await new Promise(ok => setTimeout(ok, 6000)); return 'skrevet ' + n"
starte -nullstill -utskrift -side /bro/prove/index.html -js "$ARKET"; til 'js ' 60 || true; grep -E 'utskrift|js ' "$(krok)" || true
skal "Tre A4-ark skrives ut på tre sider i riktig størrelse, og siden får vite det én gang" "grep -q 'js skrevet 1' \"\$(krok)\" && grep -E 'papir=210[.]0x297[.]0 svart=(179[.][5-9]|180[.][0-5])x(249[.][5-9]|250[.][0-5]) sider=3' \"\$(krok)\""
starte -nullstill -side /bro/prove/index.html -js "const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([new Uint8Array(5e6)], { type: 'application/pdf' })); a.download = 'Kart 1:10000.pdf'; a.click(); return 'lastet'"
til 'lastet ned' 40 || true; sleep 2; bilde 34-nedlasting
skal "En fil siden lager, lastes ned hel" "grep -q 'lastet ned 5000000' \"\$(krok)\""
echo "::endgroup::"

echo "::group::Uten nett"
N="$RUNNER_TEMP/sertifikat"; mkdir -p "$N"
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$N/rot.key" -out "$N/rot.pem" -days 30 -subj '/CN=Okart prove' -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign' 2> /dev/null
openssl req -newkey rsa:2048 -nodes -keyout "$N/side.key" -out "$N/side.csr" -subj '/CN=omap.stromberg.no' 2> /dev/null
printf 'subjectAltName=DNS:omap.stromberg.no\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n' > "$N/tillegg"
openssl x509 -req -in "$N/side.csr" -CA "$N/rot.pem" -CAkey "$N/rot.key" -CAcreateserial -days 30 -extfile "$N/tillegg" -out "$N/side.pem" 2> /dev/null
xcrun simctl keychain "$SIM" add-root-cert "$N/rot.pem"
tom() { sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder || true; sleep 2; }
echo '127.0.0.1 omap.stromberg.no' | sudo tee -a /etc/hosts > /dev/null; tom
sudo "$(command -v node)" tjener.mjs "$N/side.pem" "$N/side.key" > "$UT/logg/tjener.txt" 2>&1 & sleep 3
LAGRET="const s = navigator.serviceWorker; if (!s) return 'ingen service worker'; const r = await Promise.race([s.ready, new Promise(ok => setTimeout(ok, 15000))]); while (r?.active && r.active.state !== 'activated') await new Promise(ok => setTimeout(ok, 200)); return 'lagret ' + (r?.active?.state ?? 'nei')"
starte -nullstill -tjener -side '/vis?prove=1' -js "$LAGRET"
til 'js |uten nett' 40 || true; cp "$(krok)" "$UT/logg/med-tjener-appen.txt"
skal "Siden lagrer seg på telefonen" "grep -q 'js lagret activated' '$UT/logg/med-tjener-appen.txt'"
sudo pkill -f tjener.mjs || true; sleep 1; echo '--- nettet er borte' >> "$UT/logg/tjener.txt"
starte -nullstill -tjener -side '/vis?prove=1' -js "while (!document.documentElement.dataset.klar) await new Promise(ok => setTimeout(ok, 200)); return 'klar ' + document.documentElement.dataset.klar"
til 'js |uten nett' 40 || true; sleep 1; bilde 23-uten-nett; cp "$(krok)" "$UT/logg/uten-nett-appen.txt"
skal "Siden åpner seg uten nett, og broen svarer" "grep -q 'js klar 9' '$UT/logg/uten-nett-appen.txt'"
starte -nullstill -side /inn; til 'uten nett' 40 || true; sleep 1; bilde 24-uten-nett-ikke-lagret
skal "En side som ikke er lagret, gir vår egen beskjed" "grep -q 'uten nett' \"\$(krok)\""
echo "::endgroup::"

echo "::group::Mørkt og med stor skrift"
xcrun simctl ui "$SIM" appearance dark; xcrun simctl ui "$SIM" content_size accessibility-extra-extra-large
starte -nullstill -side /inn; til 'uten nett' 40 || true; sleep 1; bilde 25-uten-nett-stor-og-mork
starte -nullstill -side '/vis?prove=1'; til 'side /vis' 30 || true; sleep 2; bilde 26-proveloype-stor-og-mork
gaa; starte -nullstill -side '/vis?prove=1&hav=1' -js "$STARTKNAPP"; til 'js startet' 60 || true; sleep 3; bilde 27-lopet-stor-og-mork
xcrun simctl ui "$SIM" appearance light; xcrun simctl ui "$SIM" content_size large
echo "::endgroup::"
sudo sed -i '' '/omap.stromberg.no/d' /etc/hosts; tom

prove test8Nei "Den som sier nei til posisjon, får vite hva det betyr"
skal "Appen spør om posisjon bare én gang, og først når løperen trykker" "[ \$(grep -c 'spør om posisjon' '$UT/logg/test8Nei-appen.txt') = 1 ] && [ \$(grep -c 'spør om posisjon' '$UT/logg/test1ForsteGang-appen.txt') = 1 ]"
skal "Stedet står aldri i loggen" "! grep -r -E '27\.4|65\.11' '$UT/logg' --include='*-appen.txt'"
cp ~/Library/Logs/DiagnosticReports/Okart* "$UT/logg/" 2> /dev/null || true
skal "Appen krasjet aldri" "! ls '$UT/logg' | grep -E '^Okart.*(ips|crash)'"
exit $FEIL
