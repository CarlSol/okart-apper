# Felles for prov.sh og strom.sh. Finner en simulator, og starter den på norsk.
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
