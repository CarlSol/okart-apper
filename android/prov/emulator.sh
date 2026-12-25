#!/bin/bash
# Lager og starter en emulator på byggemaskinen hos GitHub.   android/prov/emulator.sh <utgave, for eksempel 37.2>
set -euo pipefail
UTGAVE="$1"
BILDE="system-images;android-$UTGAVE;google_apis;x86_64"
TEMP="${RUNNER_TEMP:-/tmp}"

# Emulatoren trenger tilgang til prosessoren
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee /etc/udev/rules.d/99-kvm4all.rules > /dev/null
sudo udevadm control --reload-rules
sudo udevadm trigger --name-match=kvm

# Verktøyet som ligger på maskinen fra før, er for gammelt til de nyeste utgavene. Dette er Googles eget, låst til én utgave
curl -sSfL -o "$TEMP/verktoy.zip" https://dl.google.com/android/repository/commandlinetools-linux-17093898_latest.zip
echo "004febf4fc1c08a429c3a8bb9811ce5b48c69652  $TEMP/verktoy.zip" | sha1sum -c -
unzip -q "$TEMP/verktoy.zip" -d "$TEMP/verktoy"
rm -rf "$ANDROID_HOME/cmdline-tools/okart"
mkdir -p "$ANDROID_HOME/cmdline-tools"
mv "$TEMP/verktoy/cmdline-tools" "$ANDROID_HOME/cmdline-tools/okart"
BIN="$ANDROID_HOME/cmdline-tools/okart/bin"
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"

"$BIN/sdkmanager" --install emulator platform-tools "$BILDE" > "$TEMP/sdk.log" 2>&1 < /dev/null || { tail -40 "$TEMP/sdk.log"; exit 1; }
echo no | "$BIN/avdmanager" create avd --force -n okart --package "$BILDE" --device pixel_7
printf 'hw.cpu.ncore=3\nhw.ramSize=4096\ndisk.dataPartition.size=4G\nhw.keyboard=yes\nhw.gps=yes\n' >> "$ANDROID_AVD_HOME/okart.avd/config.ini"

nohup "$ANDROID_HOME/emulator/emulator" -avd okart -port 5554 -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect -camera-back none -camera-front none > "$TEMP/emulator.log" 2>&1 &
echo "$!" > "$TEMP/emulator.pid"
for _ in $(seq 1 120); do
  if ! kill -0 "$(cat "$TEMP/emulator.pid")" 2> /dev/null; then echo "Emulatoren stoppet:"; tail -40 "$TEMP/emulator.log"; exit 1; fi
  if [ "$(timeout 20 "$ANDROID_HOME/platform-tools/adb" -s emulator-5554 shell getprop sys.boot_completed 2> /dev/null | tr -d '\r')" = 1 ]; then echo "Emulatoren er klar."; exit 0; fi
  sleep 5
done
echo "Emulatoren kom ikke i gang på ti minutter:"; tail -40 "$TEMP/emulator.log"; exit 1
