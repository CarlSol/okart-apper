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
norsk() { # starter klokka på norsk
  xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" > /dev/null
  xcrun simctl spawn "$SIM" defaults write -g AppleLanguages -array nb-NO
  xcrun simctl spawn "$SIM" defaults write -g AppleLocale nb_NO
  xcrun simctl shutdown "$SIM"; xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" > /dev/null
}
norsk
trap 'xcrun simctl shutdown "$SIM" || true; rm -rf "$UT/bygg" "$UT/prove.xcresult"' EXIT
FEIL=0
feil() { echo "::error::$1"; FEIL=1; } # resten prøves likevel, for en Mac hos GitHub kan ta lang tid å få

echo "::group::Bygger"
xcodebuild build-for-testing -project Klokke.xcodeproj -scheme OkartKlokke -destination "id=$SIM" -derivedDataPath "$UT/bygg" | xcbeautify --renderer github-actions
echo "::endgroup::"
APP="$UT/bygg/Build/Products/Debug-watchsimulator/OkartKlokke.app"
logg() { cat "$(xcrun simctl get_app_container "$SIM" "$ID" data)/Library/Application Support/prove.txt"; }

# Kjører én skjermprøve på en tom klokke, og tar vare på logg og bilder
skjermprove() { # <prøven> <navn på loggen>
  rm -rf "$UT/prove.xcresult"
  xcrun simctl shutdown "$SIM"; xcrun simctl erase "$SIM"; norsk # en tom klokke, for svarene om Helse blir husket selv om appen slettes
  xcodebuild test-without-building -project Klokke.xcodeproj -scheme OkartKlokke -destination "id=$SIM" -derivedDataPath "$UT/bygg" -resultBundlePath "$UT/prove.xcresult" -parallel-testing-enabled NO -only-testing "Skjermprover/SkjermProver/$1" > "$UT/logg/$2.txt" 2>&1 || feil "$2 gikk galt"
  echo "== $2"; grep -E 'error:|Test Case|SPØRSMÅL|TJENEREN|HJULET|LAGRET' "$UT/logg/$2.txt" | cut -c1-400 || true
  xcrun xcresulttool export attachments --path "$UT/prove.xcresult" --output-path "$UT/$2" > /dev/null || true
  logg > "$UT/logg/$2-app.txt" && grep -v 'gps feil ' "$UT/logg/$2-app.txt" || true
}

# Tolv korte turer, noen av dem mens Helse svarer sent, feil eller aldri. Hver skal ligge i Trening nøyaktig én gang
lagring() { # <navn på loggen>
  skjermprove testLagring "$1"
  local L="$UT/logg/$1-app.txt" SVAR=""
  xcrun simctl launch --terminate-running-process "$SIM" "$ID" -tell > /dev/null || true
  for _ in $(seq 60); do SVAR=$(logg | grep 'til slutt: ' | tail -1 | cut -d' ' -f2-) || true; [ -n "$SVAR" ] && break; sleep 3; done
  logg > "$L"; echo "$1: $SVAR"
  [ "$SVAR" = "til slutt: 12 turer, 12 ulike" ] && ! grep -E 'like turer i Trening: ([02-9]|1[0-9])' "$L" || feil "$1: turene ligger ikke i Trening én gang hver ($SVAR)"
}

if [ -n "${LAGRE_GANGER:-}" ]; then # bare lagringen, mange ganger på rad
  node prov/tjener.mjs "$SIM" > "$UT/logg/tjener.txt" 2>&1 & TJENER=$!
  for N in $(seq "$LAGRE_GANGER"); do lagring "testLagring-$N"; done
  kill $TJENER || true
  exit $FEIL
fi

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
  xcrun simctl launch --terminate-running-process "$SIM" "$ID" -nullstill -vis "$1" -okk "$OKK" "${@:3}" > /dev/null
  sleep 5
  xcrun simctl io "$SIM" screenshot "$UT/bilder/$2.png" 2> /dev/null
}
for S in sedeg klar-uten klar strekket posten hele plukk-hele tall tider snitt imaal siste lengde borte varsling sider valg laast-valg tatt feilpost bekreft kart kart-ut kart-inn her hvortil tilbake tilbake-feil tilbake-hull framme resultat lagre lagrer lagret ikkeLagret slett; do vis "$S" "$S"; done
for S in sedeg klar valg bekreft hvortil resultat lagre lagrer lagret ikkeLagret; do vis "$S" "$S-stor-skrift" -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityM; done
xcrun simctl terminate "$SIM" "$ID" || true
echo "::endgroup::"
logg > "$UT/logg/skjermer.txt"; cat "$UT/logg/skjermer.txt"

echo "::group::En hel tur med trykk"
xcrun simctl uninstall "$SIM" "$ID"
node prov/tjener.mjs "$SIM" > "$UT/logg/tjener.txt" 2>&1 & TJENER=$!
lagring testLagring
for P in testEnHelTur testUtenHelse testNettetSvikter; do skjermprove "$P" "$P"; done
kill $TJENER || true
cat "$UT/logg/tjener.txt"
echo "::endgroup::"
exit $FEIL
