# Felles for prov.sh, prov-trygg.sh og strom.sh. Finner en simulator, og starter den på norsk.
ID=no.stromberg.okart
SIM=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
alle = json.load(sys.stdin)["devices"]
print(next(d["udid"] for r in sorted(alle, reverse=True) if "iOS" in r for d in alle[r] if d["name"] == sys.argv[1]))' "$MODELL")
echo "Simulator: $MODELL, $SIM"
xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" > /dev/null
xcrun simctl spawn "$SIM" defaults write -g AppleLanguages -array nb-NO
xcrun simctl spawn "$SIM" defaults write -g AppleLocale nb_NO
xcrun simctl shutdown "$SIM"; xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" > /dev/null
xcrun simctl status_bar "$SIM" override --batteryLevel 80 --batteryState discharging --cellularBars 4 --wifiBars 3
mappe() { xcrun simctl get_app_container "$SIM" "$ID" data; }
krok() { echo "$(mappe)/Library/Application Support/krok.txt"; }
bilde() { xcrun simctl io "$SIM" screenshot "$UT/bilder/$1.png" 2> /dev/null; }
FEIL=0
skal() { if eval "$2"; then echo "ja   $1"; echo "| ja | $1 |" >> "$UT/resultat.md"; else echo "::error::$1"; echo "| **NEI** | $1 |" >> "$UT/resultat.md"; FEIL=1; fi; }
# Venter til en linje i loggen fra appen passer
til() { for _ in $(seq "$2"); do grep -q -E "$1" "$(krok)" 2> /dev/null && return 0; sleep 1; done; echo "Ventet $2 s på: $1"; return 1; }
STARTKNAPP="const k = document.querySelector('#start'); while (k.hidden || k.disabled) await new Promise(ok => setTimeout(ok, 500)); k.click(); return 'startet'"

# Resten er til skjermprøvene. KLASSE er navnet på klassen i Skjermprover/
prove() { # én prøve om gangen, så loggen fra appen hører til den
  echo "::group::$1"
  # Maskinene hos GitHub kan være så trege at telefonen ikke rekker å svare. Da får prøven én sjanse til, og det står i resultatet
  local GANG OK=false HVA="$2"
  for GANG in 1 2; do
    if xcodebuild test-without-building -project Okart.xcodeproj -scheme Okart -destination "id=$SIM" -derivedDataPath "$BYGG" -resultBundlePath "$RESULTATER/$1-$GANG.xcresult" -parallel-testing-enabled NO -only-testing:"Skjermprover/$KLASSE/$1" > "$UT/logg/$1.txt" 2>&1; then OK=true; break; fi
    cp "$(krok)" "$UT/logg/$1-gang$GANG-appen.txt" 2> /dev/null || true
    grep 'error:' "$UT/logg/$1.txt" | sed "s/^/gang $GANG: /" | tee -a "$UT/logg/feilet.txt" || true
    ro
  done
  if $OK && [ "$GANG" = 2 ]; then HVA="$HVA (på andre forsøk)"; fi
  grep -E 'SPØRSMÅL|BROEN|STOPPET|SPORET|error:|Test Case' "$UT/logg/$1.txt" || true
  xcrun xcresulttool export attachments --path "$RESULTATER/$1-$GANG.xcresult" --output-path "$UT/bilder/$1" > /dev/null || true
  cp "$(krok)" "$UT/logg/$1-appen.txt" 2> /dev/null || true
  cp "$(mappe)/Library/Application Support/lop/"*.tilstand "$UT/logg/$1.json" 2> /dev/null || true
  echo "::endgroup::"
  skal "$HVA" "$OK"
}
# Venter til maskinen har ro. En ny simulator har mye å gjøre de første minuttene
ro() { for _ in $(seq 30); do [ "$(sysctl -n vm.loadavg | awk '{print int($2)}')" -lt 6 ] && break; sleep 10; done; echo "last: $(sysctl -n vm.loadavg)"; }
signaler() { grep -o -E 'signal [^ ]+ spilt=[01]' "$UT/logg/$1-appen.txt" | sed 's/signal //; s/ spilt=1//' | paste -sd ' ' - || true; }
