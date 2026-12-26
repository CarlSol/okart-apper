#!/bin/bash
# Slår på delen for Apple Watch i prosjektfilen, når apple/Klokke/ er klar. Den blir da bygget og pakket sammen med appen. Se les-meg.md.
#   bash apple/Okart/klokke.sh
set -euo pipefail
cd "$(dirname "$0")"
for F in App Kjerne Info.plist Klokke.entitlements; do [ -e "../Klokke/$F" ] || { echo "apple/Klokke/$F mangler"; exit 1; }; done
python3 - Okart.xcodeproj/project.pbxproj <<'P'
import re, sys
fil = sys.argv[1]; t = open(fil, encoding='utf-8').read()
ny, antall = re.subn(r'/\*KLOKKE (.*?)\s*KLOKKE\*/', r'\1', t)
open(fil, 'w', encoding='utf-8', newline='\n').write(ny)
print(f'Klokka er på ({antall} steder)' if antall else 'Klokka var alt på')
P
