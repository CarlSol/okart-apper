#!/bin/bash
# Prøver klokkeappen i en simulator på en Mac hos GitHub, og tar bilder av alle skjermene.
#   bash apple/Klokke/prov.sh "Apple Watch SE 3 (40mm)" ut
set -euo pipefail
cd "$(dirname "$0")"
MODELL="$1"; UT="$(mkdir -p "$2" && cd "$2" && pwd)"
ID=no.stromberg.okart.watchkitapp; OKK="$(cd ../../felles/pakke && pwd)/prove-apple.okk"
mkdir -p "$UT/bilder" "$UT/logg"

xcrun simctl list devices available | grep -E '^--|Watch'
SIM=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
alle = json.load(sys.stdin)["devices"]
print(next(d["udid"] for r in sorted(alle, reverse=True) if "watchOS" in r for d in alle[r] if d["name"] == sys.argv[1]))' "$MODELL")
echo "Simulator: $MODELL, $SIM"
xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" > /dev/null
xcrun simctl spawn "$SIM" defaults write -g AppleLanguages -array nb-NO
xcrun simctl spawn "$SIM" defaults write -g AppleLocale nb_NO
xcrun simctl shutdown "$SIM"; xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" > /dev/null
trap 'xcrun simctl shutdown "$SIM" || true; rm -rf "$UT/bygg" "$UT/prove.xcresult"' EXIT
FEIL=0
feil() { echo "::error::$1"; FEIL=1; } # resten prøves likevel, for en Mac hos GitHub kan ta lang tid å få

echo "::group::Bygger"
xcodebuild build-for-testing -project Klokke.xcodeproj -scheme OkartKlokke -destination "id=$SIM" -derivedDataPath "$UT/bygg" | xcbeautify --renderer github-actions
echo "::endgroup::"
APP="$UT/bygg/Build/Products/Debug-watchsimulator/OkartKlokke.app"
logg() { cat "$(xcrun simctl get_app_container "$SIM" "$ID" data)/Library/Application Support/prove.txt"; }

# De samme prøvene som på Linux, men på klokka: hele fasiten, og hele appen uten skjermen
echo "::group::Reglene og kjernen på klokka"
for P in Regler:OkartRegler Klokke/Kjerne:KlokkeKjerne; do
  (cd "../${P%%:*}" && xcodebuild test -scheme "${P##*:}" -destination "id=$SIM" -derivedDataPath "$UT/bygg-kjerne" -parallel-testing-enabled NO > "$UT/logg/${P##*:}.txt" 2>&1) || feil "Prøvene i ${P%%:*} gikk galt på klokka"
  grep -E 'error:|Executed' "$UT/logg/${P##*:}.txt" | tail -3 || true
done
rm -rf "$UT/bygg-kjerne"
echo "::endgroup::"

echo "::group::Bilder av skjermene"
xcrun simctl install "$SIM" "$APP"
vis() { # <skjerm> <navn på bildet>
  xcrun simctl launch --terminate-running-process "$SIM" "$ID" -nullstill -vis "$1" -okk "$OKK" > /dev/null
  sleep 5
  xcrun simctl io "$SIM" screenshot "$UT/bilder/$2.png" 2> /dev/null
}
for S in sedeg klar-uten klar strekket posten hele plukk-hele tall tider snitt imaal siste lengde borte varsling sider valg laast-valg tatt feilpost bekreft kart kart-ut kart-inn her hvortil tilbake tilbake-feil tilbake-hull framme resultat lagre slett; do vis "$S" "$S"; done
if xcrun simctl ui "$SIM" content_size accessibility-large; then
  for S in sedeg klar valg bekreft hvortil resultat lagre; do vis "$S" "$S-stor-skrift"; done
  xcrun simctl ui "$SIM" content_size large
fi
xcrun simctl terminate "$SIM" "$ID" || true
echo "::endgroup::"
logg > "$UT/logg/skjermer.txt"; cat "$UT/logg/skjermer.txt"

echo "::group::En hel tur med trykk"
xcrun simctl uninstall "$SIM" "$ID"
node prov/tjener.mjs "$SIM" > "$UT/logg/tjener.txt" 2>&1 & TJENER=$!
xcodebuild test-without-building -project Klokke.xcodeproj -scheme OkartKlokke -destination "id=$SIM" -derivedDataPath "$UT/bygg" -resultBundlePath "$UT/prove.xcresult" -parallel-testing-enabled NO > "$UT/logg/skjermprove.txt" 2>&1 || feil "En prøve med trykk gikk galt"
kill $TJENER || true
grep -E 'error:|Test Case|SPØRSMÅL|TJENEREN' "$UT/logg/skjermprove.txt" || true
xcrun xcresulttool export attachments --path "$UT/prove.xcresult" --output-path "$UT/skjermprove" || true
logg > "$UT/logg/tur.txt" && cat "$UT/logg/tur.txt" || true
cat "$UT/logg/tjener.txt"
echo "::endgroup::"
exit $FEIL
