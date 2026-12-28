#!/bin/bash
# Bygger pakken for en ekte iPhone og ser over den. Den blir ikke signert for App Store her. Det skjer når den sendes (../Maaling/send.sh, fra apple-testflight.yml).
#   bash apple/Okart/pakke.sh <sted>.xcarchive <byggnummer> <Prove|Release> [team]
set -euo pipefail
cd "$(dirname "$0")"
PAKKE="$1"; NR="$2"; SLAG="$3"
xcodebuild archive -project Okart.xcodeproj -scheme Okart -configuration "$SLAG" -destination 'generic/platform=iOS' -archivePath "$PAKKE" \
  CURRENT_PROJECT_VERSION="$NR" CODE_SIGNING_ALLOWED=NO ${4:+DEVELOPMENT_TEAM="$4"} | xcbeautify --renderer github-actions
APP="$PAKKE/Products/Applications/Okart.app"
feil() { echo "::error::$1"; exit 1; }

# Uten signatur kommer ikke rettighetene med i pakken, og da tar ikke Apple dem med når den signeres. Denne signaturen er tom og byttes ut
KLOKKE="$APP/Watch/OkartKlokke.app"
[ -x "$KLOKKE/OkartKlokke" ] || feil "Klokkeappen er ikke med"
codesign --force --sign - --entitlements ../Klokke/Klokke.entitlements --generate-entitlement-der "$KLOKKE"
codesign --force --sign - --entitlements Okart.entitlements --generate-entitlement-der "$APP"
codesign -d --entitlements - --xml "$APP" 2> /dev/null | grep -q 'applinks:omap.stromberg.no' || feil "Rettighetene mangler"

plutil -p "$APP/Info.plist"
les() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Info.plist"; }
[ "$(les CFBundleIdentifier)" = no.stromberg.okart ] || feil "Gal id"
[ "$(les CFBundleVersion)" = "$NR" ] || feil "Galt byggnummer"
[ "$(les MinimumOSVersion)" = 16.0 ] || feil "Krever en annen iOS enn vi vil"
for F in PrivacyInfo.xcprivacy Assets.car nb.json start.wav post.wav maal.wav feil.wav; do [ -f "$APP/$F" ] || feil "$F mangler"; done
[ -f "$APP/Settings.bundle/Root.plist" ] || feil "Valget «Rolige varsler» mangler"
# Klokka må ha samme utgave og nummer som iPhone-appen, ellers sier Apple nei
klokka() { /usr/libexec/PlistBuddy -c "Print :$1" "$KLOKKE/Info.plist"; }
{ [ "$(klokka CFBundleIdentifier)" = no.stromberg.okart.watchkitapp ] && [ "$(klokka WKCompanionAppBundleIdentifier)" = no.stromberg.okart ]; } || feil "Gal id på klokka"
for F in CFBundleVersion CFBundleShortVersionString CFBundleDisplayName; do [ "$(klokka $F)" = "$(les $F)" ] || feil "Klokka har en annen $F"; done
codesign -d --entitlements - --xml "$KLOKKE" 2> /dev/null | grep -q 'com.apple.developer.healthkit' || feil "Klokka mangler HealthKit"
[ -f "$KLOKKE/PrivacyInfo.xcprivacy" ] || feil "Klokka mangler personvernfilen"
strings "$APP/Okart" > "$PAKKE.txt"
if [ "$SLAG" = Release ]; then
  { [ "$(les CFBundleShortVersionString)" = 1.0 ] && [ "$(les CFBundleDisplayName)" = "O-kart" ]; } || feil "Galt navn eller gal utgave"
  [ ! -e "$APP/bro" ] || feil "Prøvesidene skal ikke være i den ekte appen"
  ! grep -E 'prove=1|bro/prove' "$PAKKE.txt" || feil "Prøvekoden skal ikke være i den ekte appen"
else
  { [ "$(les CFBundleShortVersionString)" = 0.9 ] && [ "$(les CFBundleDisplayName)" = "O-kart prøve" ]; } || feil "Galt navn eller gal utgave"
  [ -f "$APP/bro/prove/lop.js" ] || feil "Prøvesidene mangler"
fi
# Valgene og loggen til simulatorprøvene skal ikke være med i noen av dem
! grep -E 'krok\.txt|nullstill|js64|svart=' "$PAKKE.txt" || feil "Krokene til prøvene er med"
# Trygg trening er på pause, og skal ikke være med i noen utgave herfra. Bare adressen som åpnes i nettleseren, står igjen. Det står det samme i App Store Connect
! grep -h -i 'trygg' "$PAKKE.txt" "$APP/nb.json" "$APP/Info.plist" | grep -v -x -E '/trygg/?' || feil "Trygg trening er med i pakken"
# Bare Apples egne biblioteker, og ingen egen kode som bruker nettet. Det er bare nettvisningen som gjør det. Navnet som er unntatt, er bare en del av listen over hva en app kan svare på
! otool -L "$APP/Okart" | tail -n +2 | awk '{print $1}' | grep -v -E '^(/System/Library|/usr/lib)/' || feil "Fremmed bibliotek"
! grep 'URLSession' "$PAKKE.txt" | grep -v 'handleEventsForBackgroundURLSession' || feil "Appen skal ikke sende noe selv"
! grep -l -r -E 'URLSession|NWConnection|URLRequest\(url: url' App Kjerne || feil "Appen skal ikke sende noe selv"
echo "Pakken er i orden: $SLAG, $(du -sh "$APP" | cut -f1)"
