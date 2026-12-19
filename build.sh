#!/bin/zsh
# Builds "dist/Celular Espejo.app". Usage: ./build.sh [debug|release|universal|test]
set -e
cd "${0:A:h}"
MODE=${1:-release}; VERSION=$(cat VERSION)
if [[ $MODE == test ]]; then
  # Without Xcode, Swift does not find its own testing macros.
  PLUGINS=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
  [[ $(xcode-select -p) == *CommandLineTools* ]] && FLAGS=(-Xswiftc -plugin-path -Xswiftc $PLUGINS)
  exec swift test $FLAGS
fi
case $MODE in
  debug) FLAGS=(-c debug) ;;
  release) FLAGS=(-c release) ;;
  universal) FLAGS=(-c release --arch arm64 --arch x86_64) ;;
  *) echo "Usage: ./build.sh [debug|release|universal|test]"; exit 1 ;;
esac
swift build $FLAGS --product CelularEspejo
APP="dist/Celular Espejo.app"; RES="$APP/Contents/Resources"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$RES/scrcpy-icons"
cp "$(swift build $FLAGS --show-bin-path)/CelularEspejo" "$APP/Contents/MacOS/"
cp -R Resources/AppIcon.icns Resources/*.lproj "$RES/"
# Adjusts trackpad scrolling inside scrcpy.
clang -dynamiclib -fobjc-arc -O2 -framework AppKit -mmacosx-version-min=13.0 -arch arm64 -arch x86_64 Helper/ScrollFix.m -o "$RES/ScrollFix.dylib"
codesign --force --sign - "$RES/ScrollFix.dylib"
# scrcpy shows this icon in the Dock while the phone is on screen.
for NAME in scrcpy disconnected; do
  sips -s format png -Z 256 Resources/AppIcon.icns --out "$RES/scrcpy-icons/$NAME.png" >/dev/null
done
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleExecutable</key><string>CelularEspejo</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>dev.leodev.celular-espejo</string>
<key>CFBundleName</key><string>Celular Espejo</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSLocalNetworkUsageDescription</key><string>Finds your phone on the Wi-Fi network. / Busca tu celular en la red Wi-Fi.</string>
<key>NSBonjourServices</key><array><string>_adb-tls-connect._tcp</string><string>_adb-tls-pairing._tcp</string></array>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "$APP"
