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

prove() { # én prøve om gangen, så loggen fra appen hører til den
  echo "::group::$1"
  # Maskinene hos GitHub kan være så trege at telefonen ikke rekker å svare. Da får prøven én sjanse til, og det står i resultatet
  local GANG OK=false HVA="$2"
  for GANG in 1 2; do
    if xcodebuild test-without-building -project Okart.xcodeproj -scheme Okart -destination "id=$SIM" -derivedDataPath "$BYGG" -resultBundlePath "$RESULTATER/$1-$GANG.xcresult" -parallel-testing-enabled NO -only-testing:"Skjermprover/SkjermProver/$1" > "$UT/logg/$1.txt" 2>&1; then OK=true; break; fi
    cp "$(krok)" "$UT/logg/$1-gang$GANG-appen.txt" 2> /dev/null || true
    grep 'error:' "$UT/logg/$1.txt" | sed "s/^/gang $GANG: /" | tee -a "$UT/logg/feilet.txt" || true
    ro
  done
  if $OK && [ "$GANG" = 2 ]; then HVA="$HVA (på andre forsøk)"; fi
  grep -E 'SPØRSMÅL|BROEN|STOPPET|error:|Test Case' "$UT/logg/$1.txt" || true
  xcrun xcresulttool export attachments --path "$RESULTATER/$1-$GANG.xcresult" --output-path "$UT/bilder/$1" > /dev/null || true
  cp "$(krok)" "$UT/logg/$1-appen.txt" 2> /dev/null || true
  cp "$(mappe)/Library/Application Support/lop/"*.tilstand "$UT/logg/$1.json" 2> /dev/null || true
  echo "::endgroup::"
  skal "$HVA" "$OK"
}
# Venter til maskinen har ro. En ny simulator har mye å gjøre de første minuttene
ro() { for _ in $(seq 30); do [ "$(sysctl -n vm.loadavg | awk '{print int($2)}')" -lt 6 ] && break; sleep 10; done; echo "last: $(sysctl -n vm.loadavg)"; }
signaler() { grep -o -E 'signal [^ ]+ spilt=[01]' "$UT/logg/$1-appen.txt" | sed 's/signal //; s/ spilt=1//' | paste -sd ' ' - || true; }

ro
prove test1ForsteGang "Telefonen spør om posisjon og varsler, og siden får svaret"
prove test2Broen "Alle kallene i broen svarer riktig"
prove test3Laasen "En ramme inni siden får ikke svar på broen"
skal "Appen avviste meldingen fra rammen" "grep -q 'avvist ramme' '$UT/logg/test3Laasen-appen.txt'"
prove test4FremmedeSteder "Et fremmed sted åpnes i nettleseren, og innlogging hos andre blir forklart"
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
skal "Siden åpner seg uten nett, og broen svarer" "grep -q 'js klar 8' '$UT/logg/uten-nett-appen.txt'"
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
