#!/usr/bin/env bash
# iOS 26, unsigned arm64 bundle for the owner's device.
set -euo pipefail
export LC_ALL=en_US.UTF-8
APP=Payload/SosyEditAI.app
W=$APP/PlugIns/Pulse.appex
mkdir -p "$W"
python3 - <<'PY'
import plistlib,struct,zlib,math
app="Payload/SosyEditAI.app"
def info(name,path):
 d=dict(CFBundleIdentifier="com.sosymixer.sosyeditai"+("" if name=="SosyEditAI" else ".pulse"),CFBundleName=name,CFBundleDisplayName=name,CFBundleExecutable=name,CFBundlePackageType="APPL" if name=="SosyEditAI" else "XPC!",CFBundleVersion="6",CFBundleShortVersionString="1.0",MinimumOSVersion="26.0",UIDeviceFamily=[1],CFBundleSupportedPlatforms=["iPhoneOS"],CFBundleInfoDictionaryVersion="6.0")
 if name=="SosyEditAI":
  d.update(CFBundleDisplayName="Sosy Edit AI",NSPhotoLibraryAddUsageDescription="Save your rendered MP4 to Photos.",NSPhotoLibraryUsageDescription="Select your own clips and still photos to edit on this device.",UILaunchScreen={},CFBundleIconFiles=["Icon60"],CFBundleIcons={"CFBundlePrimaryIcon":{"CFBundleIconFiles":["Icon60"]}},NSSpeechRecognitionUsageDescription="Videodaki konuşmaları cihazda zamanlı altyazıya dönüştür.",NSSupportsLiveActivities=True,CADisableMinimumFrameDurationOnPhone=True,ITSAppUsesNonExemptEncryption=False,UIFileSharingEnabled=False,LSSupportsOpeningDocumentsInPlace=True,UISupportedInterfaceOrientations=["UIInterfaceOrientationPortrait","UIInterfaceOrientationLandscapeLeft","UIInterfaceOrientationLandscapeRight"])
 else:d["NSExtension"]={"NSExtensionPointIdentifier":"com.apple.widgetkit-extension"}
 plistlib.dump(d,open(path+"/Info.plist","wb"))
info("SosyEditAI",app)
info("Pulse",app+"/PlugIns/Pulse.appex")
def chunk(k,d):return struct.pack(">I",len(d))+k+d+struct.pack(">I",zlib.crc32(k+d))
for n in [2,3]:
 w=60*n
 data=bytearray()
 for j in range(w):
  data.append(0)
  for i in range(w):
   x,y=(i+.5)/w,(j+.5)/w
   def sat(z):return max(0,min(1,z))
   def mix(a,b,f):return tuple(i+(j-i)*sat(f) for i,j in zip(a,b))
   c=mix((246,251,255),(206,213,253),.7*x+.25*y)
   for side in (0,1):
    u,v=(x,y) if side==0 else (1-x,1-y)
    t=(u-.128)/.65
    if 0<t<1:
     mid=.76-.56*t+.095*math.sin(2*math.pi*t)-.088
     band=.118*math.sin(math.pi*t)**.6
     a=(v-mid)/band
     c=mix(c,(61,68,197),math.exp(-((a-1.08)*1.65)**2)*.14)
     if abs(a)<=1:
      tone=mix((74,47,206),(26,195,243),t*t+.14*a)
      c=mix(tone,(247,255,255),.68*math.exp(-((a+.92)*7)**2))
   data.extend(round(sat(n/255)*255) for n in c)
 open(app+"/Icon60@%dx.png"%n,"wb").write(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,w,8,2,0,0,0))+chunk(b"IDAT",zlib.compress(data))+chunk(b"IEND",b""))
PY
compile() {
 xcrun --sdk iphoneos swiftc -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" -target arm64-apple-ios26.0 -swift-version 5 -suppress-warnings -parse-as-library "$@"
}
xcodebuild -version
echo 'Building the Live Activity'
compile -module-name SosyPulse -application-extension -Xlinker -rpath -Xlinker '@executable_path/Frameworks' Shared.swift Pulse.swift -o "$W/Pulse"
files=()
for f in *.swift; do if [[ "$f" != Pulse.swift ]]; then files+=("$f"); fi; done
source Runtime.sh iphoneos "$APP" arm64-apple-ios26.0
echo "Building the editor from ${#files[@]} Swift files"
compile -module-name SosyApp -O -whole-module-optimization "${native_flags[@]}" "${files[@]}" -o "$APP/SosyEditAI"
echo "Checking the bundle"
test "$(xcrun lipo -archs "$APP/SosyEditAI")" = arm64
xcrun otool -L "$APP/SosyEditAI" | grep -F '@rpath/llama.framework/llama'
xcrun otool -l "$APP/SosyEditAI" | grep -F 'path @executable_path/Frameworks'
echo "PASS dynamic library reference and loader path"
test "$(xcrun lipo -archs "$W/Pulse")" = arm64
plutil -lint "$APP/Info.plist" "$W/Info.plist"
ditto -c -k --norsrc --keepParent Payload SosyEditAI.ipa
python3 - <<'VERIFY'
import plistlib, zipfile, struct, hashlib
with zipfile.ZipFile("SosyEditAI.ipa") as z:
 assert not z.testzip()
 lib="Payload/SosyEditAI.app/Frameworks/llama.framework/"
 assert struct.unpack("<II",z.read(lib+"llama")[:8])==(0xfeedfacf,0x0100000c)
 assert plistlib.loads(z.read(lib+"Info.plist"))["CFBundleExecutable"]=="llama"
 assert not any(n.lower().endswith(".gguf") for n in z.namelist())
 print("PASS arm64 local inference framework included, no weights or user media")
 for path,exe in [("Payload/SosyEditAI.app/","SosyEditAI"),("Payload/SosyEditAI.app/PlugIns/Pulse.appex/","Pulse")]:
  pl=plistlib.loads(z.read(path+"Info.plist"))
  assert pl["CFBundleExecutable"]==exe and pl["MinimumOSVersion"]=="26.0"
  assert struct.unpack("<II",z.read(path+exe)[:8])==(0xfeedfacf,0x0100000c)
print("IPA SHA-256", hashlib.sha256(open("SosyEditAI.ipa","rb").read()).hexdigest())
VERIFY

