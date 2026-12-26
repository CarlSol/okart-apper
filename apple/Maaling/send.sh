#!/bin/bash
# Signerer en pakke hos Apple og sender den til TestFlight, for måleappen og for O-kart. Kjøres bare av apple-testflight.yml, som gir hemmelighetene.
set -euo pipefail
cd "$(dirname "$0")"
PAKKE="$1"; HEMMELIG="$RUNNER_TEMP/nokkel"
for NAVN in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8 APPLE_TEAM_ID; do
  [ -n "${!NAVN:-}" ] || { echo "::error::Hemmeligheten $NAVN mangler. Legg den inn i miljøet «testflight». Se apple/les-meg.md."; exit 1; }
done
trap 'rm -rf "$HEMMELIG"' EXIT
umask 077; mkdir -p "$HEMMELIG"
printf '%s\n' "$ASC_KEY_P8" | tr -d '\r' > "$HEMMELIG/nokkel.p8"
openssl pkey -in "$HEMMELIG/nokkel.p8" -noout 2> /dev/null || { echo "::error::ASC_KEY_P8 er ikke en hel nøkkel. Ta med alt i filen, også den første og den siste linjen."; exit 1; }
cp Eksport.plist "$HEMMELIG/Eksport.plist"
/usr/libexec/PlistBuddy -c "Add :teamID string $APPLE_TEAM_ID" "$HEMMELIG/Eksport.plist"
export -n ASC_KEY_P8

LOGG="$HEMMELIG/logg.txt"
# Bare Apples egne programmer i stien: rsync fra Homebrew får pakkingen til å feile
if ! PATH=/usr/bin:/bin:/usr/sbin:/sbin xcodebuild -exportArchive -archivePath "$PAKKE" -exportPath "$HEMMELIG/ut" -exportOptionsPlist "$HEMMELIG/Eksport.plist" \
  -allowProvisioningUpdates -authenticationKeyPath "$HEMMELIG/nokkel.p8" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" 2>&1 | tee "$LOGG"; then
  grep -q -i 'cloud signing permission' "$LOGG" && echo "::error::Nøkkelen har ikke lov til å signere. Lag en ny med rollen Admin."
  grep -q -i -E 'agreement' "$LOGG" && echo "::error::Apple venter på at en avtale blir godtatt. Logg inn på developer.apple.com/account og appstoreconnect.apple.com og se etter en melding øverst."
  grep -q -i -E 'app record|no suitable application' "$LOGG" && echo "::error::Fant ikke appen i App Store Connect. Lag den med app-id-en ${APP_ID:-no.stromberg.okart.maaling}."
  grep -q -i -E 'doesn.t (support|include)|entitlement|capabilit' "$LOGG" && echo "::error::App-id-en mangler et kryss. For O-kart må «Associated Domains» og «Time Sensitive Notifications» være krysset av, og «HealthKit» for klokka. Se apple/Okart/til-app-store.md."
  exit 1
fi
echo "Sendt. Den er klar i TestFlight etter 10 til 30 minutter."
