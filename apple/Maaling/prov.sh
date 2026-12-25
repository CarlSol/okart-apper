#!/bin/bash
# Prøver måleappen i en simulator på en Mac hos GitHub, og tar bilder av alle skjermene.
#   bash apple/Maaling/prov.sh "iPhone 17e" ut
set -euo pipefail
cd "$(dirname "$0")"
MODELL="$1"; UT="$(mkdir -p "$2" && cd "$2" && pwd)"
ID=no.stromberg.okart.maaling
mkdir -p "$UT/bilder" "$UT/logg"

SIM=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
alle = json.load(sys.stdin)["devices"]
print(next(d["udid"] for r in sorted(alle, reverse=True) if "iOS" in r for d in alle[r] if d["name"] == sys.argv[1]))' "$MODELL")
echo "Simulator: $MODELL, $SIM"
xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" > /dev/null
xcrun simctl spawn "$SIM" defaults write -g AppleLanguages -array nb-NO
xcrun simctl spawn "$SIM" defaults write -g AppleLocale nb_NO
xcrun simctl shutdown "$SIM"; xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" > /dev/null
trap 'xcrun simctl shutdown "$SIM" || true; rm -rf "$UT/bygg" "$UT/prove.xcresult"' EXIT

# En tur fram og tilbake midt i Atlanterhavet, to meter i sekundet
gaa() { xcrun simctl location "$SIM" start --speed=2 --interval=1 0,-30 0.02,-30 0,-30; }

echo "::group::Bygger"
xcodebuild build-for-testing -project Maaling.xcodeproj -scheme Maaling -destination "id=$SIM" -derivedDataPath "$UT/bygg" | xcbeautify --renderer github-actions
echo "::endgroup::"
APP="$UT/bygg/Build/Products/Debug-iphonesimulator/OkartMaaling.app"

echo "::group::Bilder av skjermene"
xcrun simctl install "$SIM" "$APP"
xcrun simctl status_bar "$SIM" override --batteryLevel 80 --batteryState discharging
for UTSEENDE in light dark; do for SKRIFT in large accessibility-extra-extra-large; do
  xcrun simctl ui "$SIM" appearance "$UTSEENDE"; xcrun simctl ui "$SIM" content_size "$SKRIFT"
  for VIS in start leter gaar spor svar nei vetikke ulov; do for BUNN in "" -bunn; do
    case "$VIS$BUNN" in leter-bunn|nei-bunn|vetikke-bunn) continue;; esac # det samme som et annet bilde
    xcrun simctl launch --terminate-running-process "$SIM" "$ID" -vis "$VIS" $BUNN > /dev/null
    sleep 3
    xcrun simctl io "$SIM" screenshot "$UT/bilder/$VIS$BUNN-$UTSEENDE-${SKRIFT%%-*}.png" 2> /dev/null
  done; done
done; done
xcrun simctl ui "$SIM" appearance light; xcrun simctl ui "$SIM" content_size large
xcrun simctl terminate "$SIM" "$ID" || true
echo "::endgroup::"

# Uten noen feilsøker på: går appen videre når en annen app er framme? Og stopper den når den ikke har bedt om posisjon i bakgrunnen?
mappe() { xcrun simctl get_app_container "$SIM" "$ID" data; }
bakgrunn() {
  xcrun simctl privacy "$SIM" grant location "$ID"
  xcrun simctl launch --terminate-running-process "$SIM" "$ID" -start -minutter 1.5 -hvert 15 "${@:2}" > /dev/null
  sleep 8
  xcrun simctl launch "$SIM" com.apple.Preferences > /dev/null
  sleep 100
  cp "$(mappe)/Library/Application Support/maaling/logg.txt" "$UT/logg/$1.txt"
  echo "$1: $(grep -c ' puls 1' "$UT/logg/$1.txt") slag med appen framme, $(grep -c ' puls [02]' "$UT/logg/$1.txt" || true) i bakgrunnen, siste linje: $(tail -1 "$UT/logg/$1.txt")"
  xcrun simctl terminate "$SIM" "$ID" || true
}
gaa
bakgrunn med-bakgrunn
bakgrunn uten-bakgrunn -utenBakgrunn
# Bare antallet GPS-punkter skiller dem: simulatoren setter ikke apper på vent, slik en ekte iPhone gjør
FEIL=0
feil() { echo "::error::$1"; FEIL=1; } # resten prøves likevel, for en Mac hos GitHub kan ta lang tid å få
[ "$(grep -c ' gps' "$UT/logg/med-bakgrunn.txt")" -ge 80 ] || feil "GPS-en stoppet i bakgrunnen"
[ "$(grep -c ' puls [02]' "$UT/logg/med-bakgrunn.txt")" -ge 60 ] || feil "Appen var ikke lenge nok i bakgrunnen"
grep -q ' slutt ferdig' "$UT/logg/med-bakgrunn.txt" || feil "Målingen ble ikke ferdig i bakgrunnen"
[ "$(grep -c ' gps' "$UT/logg/uten-bakgrunn.txt")" -lt 45 ] || feil "GPS-en gikk videre uten lov"

echo "::group::En hel måling med trykk"
xcrun simctl uninstall "$SIM" "$ID"
gaa
xcodebuild test-without-building -project Maaling.xcodeproj -scheme Maaling -destination "id=$SIM" -derivedDataPath "$UT/bygg" -resultBundlePath "$UT/prove.xcresult" -parallel-testing-enabled NO > "$UT/logg/skjermprove.txt" 2>&1 || feil "En prøve med trykk gikk galt"
grep -E 'INNSTILLINGER|SPØRSMÅL|LÅST|error:|Test Case|passed|failed' "$UT/logg/skjermprove.txt" || true
xcrun xcresulttool export attachments --path "$UT/prove.xcresult" --output-path "$UT/skjermprove" || true
cp "$(mappe)/Library/Application Support/maaling/"*.txt "$UT/logg/" || true
cat "$UT/logg/rapport.txt" || true
echo "::endgroup::"
exit $FEIL
