#!/bin/bash
# Prøver Trygg trening i en simulator på en Mac hos GitHub, mot en liksom-tjener på den samme maskinen: telefonen låst, dekningen borte, appen stoppet, hjelp, et løp samtidig, og nei midt i.
#   bash apple/Okart/prov-trygg.sh "iPhone 17e" ut/trygg
set -euo pipefail
cd "$(dirname "$0")"
MODELL="$1"; UT="$(mkdir -p "$2" && cd "$2" && pwd)"
RESULTATER="$RUNNER_TEMP/resultater-trygg"; BYGG="$RUNNER_TEMP/bygg"; KLASSE=TryggProver
mkdir -p "$UT/bilder" "$UT/logg" "$RESULTATER"
. ./simulator.sh
printf '### Trygg trening, %s\n\n| | Krav |\n|---|---|\n' "$MODELL" > "$UT/resultat.md"
trap 'xcrun simctl shutdown "$SIM" || true; pkill -f trygg-tjener.mjs || true; sudo sed -i "" "/omap.stromberg.no/d" /etc/hosts; [ -z "${GITHUB_STEP_SUMMARY:-}" ] || cat "$UT/resultat.md" >> "$GITHUB_STEP_SUMMARY"' EXIT

xcrun simctl uninstall "$SIM" "$ID" || true # så telefonen spør på nytt
xcodebuild build-for-testing -project Okart.xcodeproj -scheme Okart -destination "id=$SIM" -derivedDataPath "$BYGG" | xcbeautify --renderer github-actions

# Tjeneren har https, for iPhone tar ikke imot noe annet. Nettsiden kan ikke nås, som når barnet er uten dekning
N="$RUNNER_TEMP/trygg-sertifikat"; mkdir -p "$N"
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$N/rot.key" -out "$N/rot.pem" -days 30 -subj '/CN=Okart trygg prove' -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign' 2> /dev/null
openssl req -newkey rsa:2048 -nodes -keyout "$N/side.key" -out "$N/side.csr" -subj '/CN=localhost' 2> /dev/null
printf 'subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n' > "$N/tillegg"
openssl x509 -req -in "$N/side.csr" -CA "$N/rot.pem" -CAkey "$N/rot.key" -CAcreateserial -days 30 -extfile "$N/tillegg" -out "$N/side.pem" 2> /dev/null
xcrun simctl keychain "$SIM" add-root-cert "$N/rot.pem"
node trygg-tjener.mjs "$N/side.pem" "$N/side.key" > "$UT/logg/tjener.txt" 2>&1 &
echo '127.0.0.1 omap.stromberg.no' | sudo tee -a /etc/hosts > /dev/null; sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder || true
filene() { (cd "$(mappe)/Library/Application Support" && find trygg -type f 2> /dev/null | sort | paste -sd ' ' -) || true; }

ro
prove test1AvslaattOgGalKode "Avslått, gal kode og uten nett: telefonen blir ikke med, og ingenting sendes"
xcrun simctl launch --terminate-running-process "$SIM" "$ID" -nullstill -side /bro/prove/trygg.html -js "const c = new AudioContext(); for (let i = 0; i < 50 && c.state !== 'running'; i++) await new Promise(ok => setTimeout(ok, 100)); return 'lyd ' + c.state + ' ' + (navigator.audioSession?.type ?? 'finnes ikke')" > /dev/null
til 'js ' 40 || true; cp "$(krok)" "$UT/logg/lyd-paa-siden-appen.txt"
skal "Nettsiden får spille lyd uten et trykk, også når telefonen står på lydløs" "grep -q 'js lyd running playback' '$UT/logg/lyd-paa-siden-appen.txt'"
skal "Ingenting ligger på telefonen når den ikke er med, og GPS-en er ikke brukt" "[ -z '$(filene)' ] && ! grep -q 'trygg leting' '$UT/logg/test1AvslaattOgGalKode-appen.txt'"
prove test2LaastOgUtenDekning "Sender med telefonen låst, tar vare på alt uten dekning, og går videre etter at appen er stoppet"
prove test3Hjelp "Hjelp uten dekning: «Sendt» kommer først når tjeneren har svart"
echo "Lydene: $(signaler test3Hjelp)"
skal "Pip mens knappen holdes, og egne lyder for «ikke sendt» og «sendt»" "[ '$(signaler test3Hjelp)' = 'hold hold hold ikke sendt' ]"
prove test4LopSamtidig "Et løp og Trygg trening går samtidig, også når tjeneren ikke svarer"
echo "Signalene i løpet: $(signaler test4LopSamtidig)"
skal "Løpet merket ingenting: alle varslene kom" "[ '$(signaler test4LopSamtidig)' = 'start post post post mål' ]"
prove test5InneOgNei "Inne sendes ingen steder, og et nei fra foresatte stopper alt"
echo "Igjen på telefonen: $(filene)"
skal "Etter et nei er bare grunnen igjen på telefonen" "[ '$(filene)' = trygg/slutt ] && ! grep -E 'Ulv|Far|Gul|65[.]|b7-|[+]47' '$(mappe)/Library/Application Support/trygg/slutt'"
skal "Tjeneren fikk aldri en melding den ikke kunne lese" "! grep FEIL '$UT/logg/tjener.txt'"
skal "Steder, navn, koder og billetter står aldri i loggen" "! grep -r -E '27\.4|65\.11|Ulv|Gul 3|b7-|135790' '$UT/logg' --include='*appen.txt'"
cp ~/Library/Logs/DiagnosticReports/Okart* "$UT/logg/" 2> /dev/null || true
skal "Appen krasjet aldri" "! ls '$UT/logg' | grep -E '^Okart.*(ips|crash)'"
exit $FEIL
