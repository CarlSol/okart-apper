#!/bin/bash
# Måler hva appen gjør i et løp: når løperen løper, når hen står stille, og når GPS-en er borte. Simulatoren kan ikke måle batteriet, men den viser hvor mye arbeid appen ber telefonen om.
#   bash apple/Okart/strom.sh "iPhone 17e" ut
set -euo pipefail
cd "$(dirname "$0")"
MODELL="$1"; UT="$(mkdir -p "$2" && cd "$2" && pwd)"; BYGG="$RUNNER_TEMP/bygg"
mkdir -p "$UT/bilder"
. ./simulator.sh
printf '### Strøm, %s\n\n| | Krav |\n|---|---|\n' "$MODELL" > "$UT/resultat.md"
trap 'xcrun simctl shutdown "$SIM" || true; [ -z "${GITHUB_STEP_SUMMARY:-}" ] || cat "$UT/resultat.md" >> "$GITHUB_STEP_SUMMARY"' EXIT
# Slik den er på en ekte telefon, men med loggen
xcodebuild build -project Okart.xcodeproj -scheme Okart -configuration Prove -destination "id=$SIM" -derivedDataPath "$BYGG" SWIFT_ACTIVE_COMPILATION_CONDITIONS='PROVE KROK' | xcbeautify --renderer github-actions
xcrun simctl install "$SIM" "$BYGG/Build/Products/Prove-iphonesimulator/Okart.app"
xcrun simctl privacy "$SIM" grant location "$ID"
gaa() { xcrun simctl location "$SIM" start --speed=2.5 --interval=1 65.1170,-27.4850 65.1170,-27.5150; }
del() { echo "$(($(date +%s) * 1000)) DEL $1" >> "$UT/deler.txt"; echo "$1"; }

gaa
xcrun simctl launch --terminate-running-process "$SIM" "$ID" -nullstill -side '/vis?prove=1&hav=1' -js "$STARTKNAPP" > /dev/null
til 'følger 1' 90; sleep 5
del "Løper, siden synes"; sleep 60; bilde lopet
xcrun simctl launch "$SIM" com.apple.Preferences > /dev/null; til 'skjerm 0' 60; sleep 5 # delen begynner når siden faktisk er borte
del "Løper, telefonen i lomma"; sleep 120
xcrun simctl location "$SIM" start --speed=0.02 --interval=1 65.1170,-27.4900 65.1171,-27.4900; sleep 5
del "Står stille, de første to minuttene"; sleep 105
del "(overgang)"; sleep 25
del "Står stille lenge"; sleep 120
xcrun simctl location "$SIM" clear; del "(overgang)"; sleep 15
del "GPS-en er borte, de første ti minuttene"; sleep 560
del "(overgang)"; sleep 40
del "GPS-en er borte lenge"; sleep 180
gaa; del "(overgang)"; sleep 10
del "GPS-en er tilbake"; sleep 30
del slutt
cp "$(krok)" "$UT/appen.txt"
node strom.mjs "$UT/appen.txt" "$UT/deler.txt" | tee "$UT/tabell.md"
m() { node strom.mjs "$UT/appen.txt" "$UT/deler.txt" "$@"; }
skal "Full innsats når løperen løper" "[ '$(m innsats 'Løper, telefonen i lomma')' = full ]"
skal "Rolig når løperen har stått stille i to minutter" "[ '$(m innsats 'Står stille lenge')' = rolig ]"
skal "Hviler halve tiden når GPS-en har vært borte i ti minutter" "[ '$(m innsats 'GPS-en er borte lenge')' = 'full hvile' ]"
skal "Full innsats igjen når GPS-en er tilbake" "[ '$(m innsats 'GPS-en er tilbake')' = full ]"
skal "Telefonen rister én gang når posisjonen blir borte" "[ \$(grep -c 'signal borte' '$UT/appen.txt') = 1 ]"
skal "Ingenting sendes til siden når den ikke synes" "[ '$(m vink 'Løper, telefonen i lomma')' = 0 ]"
{ echo; cat "$UT/tabell.md"; } >> "$UT/resultat.md"
exit $FEIL
