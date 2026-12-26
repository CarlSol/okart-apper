#!/bin/bash
# Bygger klokkeappen for en ekte klokke, pakket i et tomt iPhone-skall, og ser over den. Uten signatur, så ingen nøkler trengs.
# Slik vet vi at den lar seg pakke. Den ekte pakken bygges av apple/Okart/.
#   bash apple/Klokke/pakke.sh <sted>.xcarchive
set -euo pipefail
cd "$(dirname "$0")"
xcodebuild archive -project Klokke.xcodeproj -scheme Skall -configuration Release -destination 'generic/platform=iOS' -archivePath "$1" CODE_SIGNING_ALLOWED=NO | xcbeautify --renderer github-actions
APP="$1/Products/Applications/Skall.app/Watch/OkartKlokke.app"
feil() { echo "::error::$1"; exit 1; }
[ -d "$APP" ] || feil "Klokkeappen ligger ikke i skallet"
plutil -p "$APP/Info.plist"
les() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Info.plist"; }
[ "$(les CFBundleIdentifier)" = no.stromberg.okart.watchkitapp ] || feil "Gal id"
[ "$(les WKCompanionAppBundleIdentifier)" = "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Products/Applications/Skall.app/Info.plist")" ] || feil "Klokka hører til en annen iPhone-app"
[ "$(les WKRunsIndependentlyOfCompanionApp)" = true ] || feil "Klokka må virke uten iPhone-appen"
[ "$(les MinimumOSVersion)" = 10.0 ] || feil "Krever en annen watchOS enn vi vil"
[ "$(les WKBackgroundModes:0)" = workout-processing ] || feil "Økten kan ikke gå med armen nede"
for F in PrivacyInfo.xcprivacy Assets.car; do [ -f "$APP/$F" ] || feil "$F mangler"; done
lipo -archs "$APP/OkartKlokke" | tee /dev/stderr | grep -q arm64_32 || feil "Virker ikke på klokker før Series 9"
# Prøvekoden skal ikke være med, og bare Apples egne biblioteker
strings "$APP/OkartKlokke" > "$1.txt"
! grep -E 'prove\.txt|nullstill|127\.0\.0\.1' "$1.txt" || feil "Prøvekoden er med"
grep -q 'https://omap.stromberg.no' "$1.txt" || feil "Adressen til O-kart mangler"
! otool -L "$APP/OkartKlokke" | grep -v ':$' | awk '{print $1}' | grep -v -E '^(/System/Library|/usr/lib)/' || feil "Fremmed bibliotek"
echo "Pakken er i orden: $(du -sh "$APP" | cut -f1)"
