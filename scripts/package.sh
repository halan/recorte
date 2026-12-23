#!/bin/zsh
# Create a native, script-free macOS Installer product for local testing.
set -euo pipefail
cd "${0:A:h:h}"

work=$(mktemp -d "${TMPDIR:-/tmp}/recorte-package.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
root="$work/root"
app="$root/Recorte.app"
QA=0 RECORTE_BUILD_DIR="$root" zsh build.sh "$@"
version=$(cat VERSION)
arch=$(lipo -archs "$app/Contents/MacOS/Recorte")
case "$arch" in
  arm64|x86_64) ;;
  *) echo "Expected a single native architecture, got $arch" >&2; exit 1 ;;
esac
name="Recorte-$version-$arch.pkg"
identifier=local.halan.Recorte.pkg

# Always update /Applications, even when a development copy is registered elsewhere.
pkgbuild --analyze --root "$root" "$work/components.plist"
plutil -replace 0.BundleIsRelocatable -bool NO "$work/components.plist"
pkgbuild --root "$root" --install-location /Applications --ownership recommended \
  --component-plist "$work/components.plist" --identifier "$identifier" \
  --version "$version" "$work/App.pkg"

for catalog in Resources/*.lproj; do
  locale=${catalog:t:r}
  folder="$work/Resources/$locale.lproj"
  mkdir -p "$folder"
  for page in welcome conclusion; do
    plutil -extract "$page" raw "Installer/$locale.strings" | \
      textutil -stdin -format txt -encoding UTF-8 -font Helvetica -fontsize 13 \
        -convert rtf -output "$folder/$page.rtf"
  done
done
cat > "$work/Distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="1">
  <title>Recorte $version</title>
  <welcome file="welcome.rtf"/>
  <conclusion file="conclusion.rtf"/>
  <options customize="never" require-scripts="false" hostArchitectures="$arch"/>
  <volume-check><allowed-os-versions><os-version min="14.0"/></allowed-os-versions></volume-check>
  <choices-outline><line choice="app"/></choices-outline>
  <choice id="app" visible="false"><pkg-ref id="$identifier"/></choice>
  <pkg-ref id="$identifier" version="$version" onConclusion="none">App.pkg</pkg-ref>
</installer-gui-script>
XML
productbuild --distribution "$work/Distribution.xml" --resources "$work/Resources" \
  --package-path "$work" "$work/$name"
zsh scripts/check-package.sh "$work/$name"
mkdir -p Artifacts/Installer
mv "$work/$name" Artifacts/Installer/
(
  cd Artifacts/Installer
  shasum -a 256 "$name" > "$name.sha256"
)
echo "Local test installer (unsigned): $PWD/Artifacts/Installer/$name"
