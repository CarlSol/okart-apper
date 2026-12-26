#!/bin/bash
# Ser at pakken kan ha med en app til Apple Watch. Finnes ikke apple/Klokke/ ennå, lages en tom app først. Kjøres bare på en maskin hos GitHub, for den endrer prosjektfilen.
#   bash apple/Okart/klokke-prove.sh <sted>.xcarchive
set -euo pipefail
cd "$(dirname "$0")"
if [ ! -d ../Klokke/App ]; then
  mkdir -p ../Klokke/App/Assets.xcassets/AppIcon.appiconset
  cp App/Assets.xcassets/Contents.json ../Klokke/App/Assets.xcassets/; cp App/Assets.xcassets/AppIcon.appiconset/ikon.png ../Klokke/App/Assets.xcassets/AppIcon.appiconset/
  echo '{"images":[{"filename":"ikon.png","idiom":"universal","platform":"watchos","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > ../Klokke/App/Assets.xcassets/AppIcon.appiconset/Contents.json
  printf 'import KlokkeKjerne\nimport OkartRegler\nimport SwiftUI\n\n@main\nstruct Tom: App {\n    var body: some Scene { WindowGroup { Text(verbatim: "\\(TOM) \\(Slag.post)") } }\n}\n' > ../Klokke/App/Tom.swift
  mkdir -p ../Klokke/Kjerne/Sources/KlokkeKjerne
  printf 'public let TOM = "O-kart"\n' > ../Klokke/Kjerne/Sources/KlokkeKjerne/Tom.swift
  printf '// swift-tools-version: 5.9\nimport PackageDescription\nlet package = Package(name: "KlokkeKjerne", products: [.library(name: "KlokkeKjerne", targets: ["KlokkeKjerne"])], targets: [.target(name: "KlokkeKjerne")])\n' > ../Klokke/Kjerne/Package.swift
  P=../Klokke/Info.plist; plutil -create xml1 "$P"
  for L in 'CFBundleExecutable $(EXECUTABLE_NAME)' 'CFBundleIdentifier $(PRODUCT_BUNDLE_IDENTIFIER)' 'CFBundleName O-kart' 'CFBundleDisplayName O-kart' 'CFBundlePackageType APPL' 'CFBundleShortVersionString $(MARKETING_VERSION)' 'CFBundleVersion $(CURRENT_PROJECT_VERSION)' 'WKCompanionAppBundleIdentifier no.stromberg.okart'; do plutil -insert "${L%% *}" -string "${L#* }" "$P"; done
  plutil -insert WKApplication -bool true "$P"
  plutil -create xml1 ../Klokke/Klokke.entitlements
fi
bash klokke.sh
bash pakke.sh "$1" 1 Release
KLOKKE="$1/Products/Applications/Okart.app/Watch/OkartKlokke.app"
[ -x "$KLOKKE/OkartKlokke" ] || { echo "::error::Klokkeappen kom ikke med i pakken"; exit 1; }
echo "Klokkeappen ligger i pakken: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$KLOKKE/Info.plist")"
