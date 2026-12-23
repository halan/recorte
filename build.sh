#!/bin/zsh
set -eu
cd "$(dirname "$0")"

if [[ ${QA:-0} != 1 && -z ${RECORTE_BUILD_DIR:-} && -e .git ]]; then
  exec zsh scripts/local-app.sh build "$@"
fi

version="$(cat VERSION)"
if ! [[ "$version" =~ '^(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)[.](0|[1-9][0-9]*)$' ]]; then
  echo 'VERSION must contain major.minor.patch' >&2
  exit 1
fi

app="${RECORTE_BUILD_DIR:-.}/Recorte.app"
product=Recorte
configuration=release
cache=()
if [[ ${QA:-0} == 1 ]]; then
  app="Artifacts/QA/Recorte UI Test.app"
  product=RecorteUITests
  configuration=debug
  # Keep the desktop build from invalidating Swift Testing's framework flags.
  if [[ " $* " != *" --scratch-path "* && " $* " != *" --scratch-path="* ]]; then
    cache=(--scratch-path .build/qa-ui)
  fi
fi

swift build "${cache[@]}" -c "$configuration" --product "$product" "$@"
bin="$(swift build "${cache[@]}" -c "$configuration" --show-bin-path "$@")"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
mkdir -p "$app/Contents/Helpers"
# Older incremental bundles included a native messaging host and unpacked resources.
rm -f "$app/Contents/Helpers/RecorteBrowser"
rm -rf "$app/Contents/Resources/BrowserExtension"
cp Resources/Recorte.icns "$app/Contents/Resources/"
for sourceDir in Resources/*.lproj; do
  plutil -lint -s "$sourceDir/Localizable.strings" "$sourceDir/InfoPlist.strings"
  mkdir -p "$app/Contents/Resources/${sourceDir:t}"
  cp "$sourceDir"/{InfoPlist,Localizable}.strings "$app/Contents/Resources/${sourceDir:t}/"
done

plist="$app/Contents/Info.plist"
cp Resources/Info.plist "$plist"
plutil -insert CFBundleShortVersionString -string "$version" "$plist"
if [[ "$product" == RecorteUITests ]]; then
  plutil -replace CFBundleIdentifier -string local.halan.Recorte.studio.qa "$plist"
  helper="${RECORTE_TEST_BINARY:-}"
  if [[ -z "$helper" ]]; then
    swift build -c release --product Recorte "$@"
    helper="$(swift build -c release --show-bin-path "$@")/Recorte"
  fi
  (
    cp "$helper" "$app/Contents/Helpers/RecorteTextTest"
    codesign --force --sign - "$app/Contents/Helpers/RecorteTextTest"
  )
fi
# Replace the executable atomically so a running session can finish on its current build.
cp "$bin/$product" "$app/Contents/MacOS/Recorte.new"
mv -f "$app/Contents/MacOS/Recorte.new" "$app/Contents/MacOS/Recorte"
# A trusted, consistent identity lets macOS recognize local upgrades.
identity="-"
if [[ "$product" == Recorte ]]; then identity="${RECORTE_SIGN_IDENTITY:--}"; fi
codesign --force --sign "$identity" "$app"
codesign --verify --strict "$app"
