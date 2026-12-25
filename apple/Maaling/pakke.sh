#!/bin/bash
# Bygger pakken for en ekte iPhone, uten signatur, og ser over den. Signaturen kommer når pakken sendes (apple-testflight.yml).
# Hvorfor uten: å signere allerede her krever at en iPhone er meldt inn på kontoen, og lager et nytt sertifikat for hver kjøring.
#   bash apple/Maaling/pakke.sh <sted>.xcarchive <byggnummer> [team]
set -euo pipefail
cd "$(dirname "$0")"
xcodebuild archive -project Maaling.xcodeproj -scheme Maaling -configuration Release -destination 'generic/platform=iOS' -archivePath "$1" \
  CURRENT_PROJECT_VERSION="$2" CODE_SIGNING_ALLOWED=NO ${3:+DEVELOPMENT_TEAM="$3"} | xcbeautify --renderer github-actions
APP="$1/Products/Applications/OkartMaaling.app"
plutil -p "$APP/Info.plist"
test -f "$APP/PrivacyInfo.xcprivacy"; test -f "$APP/Assets.car"
les() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Info.plist"; }
[ "$(les CFBundleIdentifier)" = no.stromberg.okart.maaling ]; [ "$(les CFBundleVersion)" = "$2" ]; [ "$(les MinimumOSVersion)" = 16.0 ]
# Prøvevalgene skal ikke være med, og ingen kode som bruker nettet
if strings "$APP/OkartMaaling" | grep -E 'utenBakgrunn|NSURLSession'; then echo "::error::Pakken har noe som ikke skal være med"; exit 1; fi
# Bare Apples egne biblioteker
otool -L "$APP/OkartMaaling" | tail -n +2 | awk '{print $1}' | grep -v -E '^(/System/Library|/usr/lib)/' && { echo "::error::Fremmed bibliotek"; exit 1; } || true
echo "Pakken er i orden."
