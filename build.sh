#!/bin/zsh
# Compila e monta build/Rings.app.
#   install  copia para ~/Applications e abre
#   release  gera build/Rings-<versão>.zip, para Apple Silicon e Intel
#
# Assinatura (opcional):
#   SIGN_ID         identidade "Developer ID Application: Nome (TEAMID)".
#                   No release, se não for definida, usa a primeira Developer ID
#                   encontrada nas Chaves; sem nenhuma, assina ad-hoc.
#   NOTARY_PROFILE  perfil salvo com `xcrun notarytool store-credentials`;
#                   com ele, o release é enviado à Apple, notarizado e grampeado.
set -e
cd "${0:A:h}"
version=1.1.0
flags=(-c release)
[[ "$1" == release ]] && flags+=(--arch arm64 --arch x86_64)
swift build $flags
app="build/Rings.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build $flags --show-bin-path)/Rings" "$app/Contents/MacOS/"
# Tira os símbolos de depuração, que guardam caminhos desta máquina.
strip -S -x "$app/Contents/MacOS/Rings"
xcrun actool AppIcon.icon --compile "$app/Contents/Resources" --app-icon AppIcon --platform macosx \
  --minimum-deployment-target 14.0 --output-partial-info-plist .build/icon.plist --errors --warnings > .build/icon.log \
  || { cat .build/icon.log; exit 1; }
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.rings</string>
  <key>CFBundleName</key><string>Rings</string>
  <key>CFBundleExecutable</key><string>Rings</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
if [[ -z "$SIGN_ID" && "$1" == release ]]; then
  SIGN_ID=$(security find-identity -v -p codesigning \
    | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)
fi
if [[ -n "$SIGN_ID" ]]; then
  # Hardened runtime + carimbo de tempo: exigidos pela notarização.
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$app"
  codesign --verify --strict --verbose=2 "$app"
  echo "Assinado com: $SIGN_ID"
else
  codesign --force --sign - "$app"
  echo "Assinado ad-hoc (sem Developer ID)"
fi
echo "Pronto: $app"
if [[ "$1" == install ]]; then
  pkill -x Rings || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/"Rings.app"
  cp -R "$app" ~/Applications/
  open ~/Applications/"Rings.app"
  echo "Instalado em ~/Applications"
fi
if [[ "$1" == release ]]; then
  zip="build/Rings-$version.zip"
  rm -f "$zip"
  ditto -c -k --keepParent "$app" "$zip"
  if [[ -n "$SIGN_ID" && -n "$NOTARY_PROFILE" ]]; then
    echo "Enviando para notarização…"
    xcrun notarytool submit "$zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    spctl --assess --type execute --verbose "$app"
    # Refaz o zip com o ticket grampeado, para abrir mesmo offline.
    rm -f "$zip"
    ditto -c -k --keepParent "$app" "$zip"
    echo "Notarizado."
  fi
  echo "Pacote: $zip"
fi
