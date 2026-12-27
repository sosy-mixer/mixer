#!/usr/bin/env bash
# This script is isolated from the release build. It generates a movie and a stereo test pulse on a fresh simulator.
set -euo pipefail
: "${RUNNER_TEMP:?run in a temporary checkout}"
RESULT="$RUNNER_TEMP/screens"
mkdir -p "$RESULT"
DEVICE=$(xcrun simctl list devices available -j | python3 -c 'import sys,json;d=json.load(sys.stdin)["devices"];print(next(v["udid"] for k in sorted(d,reverse=True) if "iOS-26" in k for v in d[k] if v["name"]=="iPhone 17 Pro"))')
echo "Testing iPhone 17 Pro in simulator with $(uname -m)"
echo 'Compile before boot to minimize concurrent memory demand'
APP="$RUNNER_TEMP/Verify.app"
mkdir -p "$APP"
python3 - "$APP" <<'PY'
import sys,plistlib
d=dict(CFBundleIdentifier="com.sosymixer.sosyeditai.verify",CFBundleName="Verify",CFBundleShortVersionString="1.0",CFBundleVersion="1",CFBundleDisplayName="Sosy Edit AI",CFBundleExecutable="Verify",CFBundlePackageType="APPL",MinimumOSVersion="26.0",UIDeviceFamily=[1],CFBundleSupportedPlatforms=["iPhoneSimulator"],CFBundleInfoDictionaryVersion="6.0",UILaunchScreen={},CADisableMinimumFrameDurationOnPhone=True,NSSupportsLiveActivities=True)
with open(sys.argv[1]+"/Info.plist","wb") as f:plistlib.dump(d,f)
PY
files=()
for f in *.swift; do if [[ "$f" != Pulse.swift ]]; then files+=("$f"); fi; done
sed 's/@main enum EndToEnd/enum EndToEnd/' Tests/DeliveryChecks.swift | sed '/static func main()/,$d' > "$RUNNER_TEMP/EndToEnd.swift"
echo '}' >> "$RUNNER_TEMP/EndToEnd.swift"
source Runtime.sh iphonesimulator "$APP" "$(uname -m)-apple-ios26.0-simulator"
echo "Compiling editor and isolated test driver"
xcrun --sdk iphonesimulator swiftc -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target "$(uname -m)-apple-ios26.0-simulator" -swift-version 5 -suppress-warnings -parse-as-library -D SOSY_SMOKE -module-name SosyCheck -whole-module-optimization "${native_flags[@]}" "${files[@]}" Tests/Simulator.swift "$RUNNER_TEMP/EndToEnd.swift" -o "$APP/Verify"
codesign --force -s - "$APP"
echo "PASS simulator editor compiled, booting simulator"
trap 'xcrun simctl shutdown "$DEVICE" || true' EXIT
python3 - "$DEVICE" <<'PY'
import sys,subprocess
subprocess.run(["xcrun","simctl","bootstatus",sys.argv[1],"-b"],timeout=270,check=True)
PY
echo "PASS simulator ready, installing app"
xcrun simctl install "$DEVICE" "$APP"
ID=com.sosymixer.sosyeditai.verify
X=$(xcrun simctl get_app_container "$DEVICE" "$ID" data)
doc="$X/Documents"
mkdir -p "$doc"
verify=-VerifyExampleModel
if [[ "${VERIFY_QWEN4B:-0}" == "1" ]]; then
  verify=-VerifyQwen4B
  echo "Testing the in-app 4B download path on a clean simulator."
else
echo "Installing isolated simulator test input. The shipping app does not include any weights."
curl -fsSL --proto '=https' --retry 2 --connect-timeout 18 --max-time 210 'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf?download=true' -o "$doc/test-model.gguf"
echo "74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db  $doc/test-model.gguf" | shasum -a 256 -c -
fi
echo 'Launching simulator verification'
xcrun simctl ui "$DEVICE" appearance light || true
xcrun simctl status_bar "$DEVICE" override --time '9:41' --batteryLevel 100 || true
xcrun simctl launch --stdout="$RUNNER_TEMP/UI.out" --stderr="$RUNNER_TEMP/UI.err" "$DEVICE" "$ID" -SosyVerify "$verify" -language tr -AppleLanguages '(tr)' -AppleLocale tr_TR
show_log(){
  test ! -f "$doc/playback" || cat "$doc/playback"
  test ! -f "$doc/stage" || cat "$doc/stage"
  for tag in import download localized revision extra; do test ! -f "$doc/$tag" || cat "$doc/$tag"; echo; done
  tail -c 1000 "$RUNNER_TEMP/UI.out" || true
  tail -c 2000 "$RUNNER_TEMP/UI.err" || true
}
reach(){
  local n=0
  while [ ! -f "$doc/$1" ]; do
    if [ -f "$doc/failed" ]; then
      echo "ERROR: Simulator failed while waiting for $1"
      cat "$doc/failed"
      show_log;exit 1
    fi
    if [ $((n%20)) -eq 10 ] && [ -f "$doc/stage" ]; then cat "$doc/stage"; echo; fi
    sleep 1
    n=$((n+1))
    if [ "$n" -gt "$2" ]; then
      echo "ERROR: Simulator timed out waiting for $1"
      show_log;exit 1
    fi
  done
}
for shot in home editor director; do
  reach "$shot" 130
  xcrun simctl io "$DEVICE" screenshot --type=png "$RESULT/$shot.png"
  sips -Z 920 -s format jpeg -s formatOptions 76 "$RESULT/$shot.png" --out "$RESULT/$shot.jpg" >/dev/null
  echo "PASS captured iPhone 17 Pro $shot"
  python3 - "$RESULT/$shot.jpg" "$shot" <<'THUMB'
import sys,base64
text=base64.b64encode(open(sys.argv[1],"rb").read()).decode()
for i in range(0,len(text),2700):print("SIMSHOW="+sys.argv[2]+"="+str(i)+"="+text[i:i+2700])
THUMB
  touch "$doc/$shot-ok"
done
echo "Testing offline AI, protected approval, render and proxy generation"
reach verified 980
for tag in import download localized revision extra; do test ! -f "$doc/$tag" || cat "$doc/$tag"; echo; done
echo
cat "$doc/verified"
echo
cat "$doc/playback"
echo
