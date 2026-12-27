#!/usr/bin/env bash
# Source this file before invoking swiftc. Third-party weights never enter the IPA.
# Args: iphoneos | iphonesimulator, app dir, target triple
set -euo pipefail
runtime_work="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/sosy-engine-b13735"
sdk="$1"
app_dir="$2"
triple="$3"
mkdir -p "$runtime_work" "$app_dir/Frameworks"
archive="$runtime_work/llama-b13735-xcframework.zip"
if [[ ! -e "$archive" ]]; then
  curl -fsSL --proto '=https' --retry 2 --connect-timeout 20 --max-time 180 'https://github.com/ggml-org/llama.cpp/releases/download/b13735/llama-b13735-xcframework.zip' -o "$archive"
fi
echo "5fadbd0e2ed55e9899d5e2e224d746d1477999aedacfa9fc2c25e36daaa19c7f  $archive" | shasum -a 256 -c -
if [[ ! -f "$runtime_work/extracted.ok" ]]; then
    ditto -x -k "$archive" "$runtime_work/pinned"
    touch "$runtime_work/extracted.ok"
fi
framework=$(python3 - "$runtime_work/pinned" "$sdk" "$triple" <<'PY'
from pathlib import Path
import plistlib,sys
root=Path(sys.argv[1])
variant="simulator" if sys.argv[2]=="iphonesimulator" else ""
arch=sys.argv[3].split("-")[0]
for info in root.rglob("*.xcframework/Info.plist"):
 for entry in plistlib.loads(info.read_bytes())["AvailableLibraries"]:
  if entry["SupportedPlatform"]=="ios" and entry.get("SupportedPlatformVariant","")==variant and arch in entry["SupportedArchitectures"]:
   f=info.parent/entry["LibraryIdentifier"]/entry["LibraryPath"]
   if (f/"llama").is_file() and (f/"Headers/llama.h").is_file():
    print(f)
    sys.exit(0)
raise SystemExit("No compatible signed-architecture slice for "+sys.argv[3])
PY
)
echo "Building the pinned inference runtime for $triple"
obj="$runtime_work/$sdk.o"
xcrun --sdk "$sdk" clang++ -std=c++17 -target "$triple" -isysroot "$(xcrun --sdk "$sdk" --show-sdk-path)" -I "$framework/Headers" -O2 -Wno-deprecated-declarations -c LocalEngine.cpp -o "$obj"
dest="$app_dir/Frameworks/llama.framework"
mkdir -p "$dest"
cp "$framework/Info.plist" "$dest/Info.plist"
cp "$framework/llama" "$dest/llama"
for entry in "$framework/"*.metallib "$framework/PrivacyInfo.xcprivacy"; do
  if [[ -f "$entry" ]]; then cp "$entry" "$dest/"; fi
done
if [[ -d "$framework/Resources" ]]; then ditto "$framework/Resources" "$dest/Resources"; fi
cp ThirdParty/llama-MIT.txt "$app_dir/llama-MIT.txt"
# Apple lipo consumes every argument after -verify_arch as an architecture.
xcrun lipo "$dest/llama" -verify_arch "${triple%%-*}"
if [[ "$sdk" == "iphonesimulator" ]]; then
  codesign --force --sign - "$dest"
fi
native_flags=(-D SOSY_LLAMA -import-objc-header NativeCore.h "$obj" -F "$(dirname "$framework")" -framework llama -lc++ -Xlinker -rpath -Xlinker '@executable_path/Frameworks')
