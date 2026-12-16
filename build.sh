#!/bin/zsh
# Compila e monta build/Rings.app. Com "install", copia para ~/Applications e abre.
set -e
cd "${0:A:h}"
swift build -c release
app="build/Rings.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/Rings "$app/Contents/MacOS/"
xcrun actool AppIcon.icon --compile "$app/Contents/Resources" --app-icon AppIcon --platform macosx \
  --minimum-deployment-target 14.0 --output-partial-info-plist .build/icon.plist --errors --warnings > .build/icon.log \
  || { cat .build/icon.log; exit 1; }
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.rings</string>
  <key>CFBundleName</key><string>Rings</string>
  <key>CFBundleExecutable</key><string>Rings</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.2</string>
  <key>CFBundleVersion</key><string>3</string>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "Pronto: $app"
if [[ "$1" == install ]]; then
  pkill -x Rings || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/"Rings.app"
  cp -R "$app" ~/Applications/
  open ~/Applications/"Rings.app"
  echo "Instalado em ~/Applications"
fi
