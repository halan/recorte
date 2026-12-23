#!/bin/zsh
# Validate the actual Installer product without installing it or requesting root access.
set -euo pipefail
(( $# == 1 )) || { echo "Usage: zsh scripts/check-package.sh <local-build.pkg>" >&2; exit 1; }
package=${1:A}
cd "${0:A:h:h}"
work=$(mktemp -d "${TMPDIR:-/tmp}/recorte-check.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
version=$(cat VERSION)
fail() { echo "Package check failed: $*" >&2; exit 1; }

pkgutil --expand-full "$package" "$work/product"
product="$work/product"
component="$product/App.pkg"
app="$component/Payload/Recorte.app"
resources="$app/Contents/Resources"
arch=$(lipo -archs "$app/Contents/MacOS/Recorte")
[[ ! -e "$app/Contents/Helpers/RecorteBrowser" && ! -e "$resources/BrowserExtension" ]] || fail "retired browser integration"
[[ ${package:t} == "Recorte-$version-$arch.pkg" ]] || fail "filename"
[[ "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" == "$version" ]] || fail "app version"
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == local.halan.Recorte.studio ]] || fail "app identifier"
[[ ! -e "$component/Scripts" && "$(ls -A "$component/Payload")" == Recorte.app ]] || fail "unexpected payload"
codesign --verify --deep --strict "$app"

check_xml() {
  [[ "$(xmllint --xpath "boolean($2)" "$1")" == true ]] || fail "$2"
}
check_xml "$product/Distribution" "/installer-gui-script[
  options/@hostArchitectures='$arch' and volume-check/allowed-os-versions/os-version/@min='14.0'
  and count(pkg-ref[@version])=1 and pkg-ref='#App.pkg' and pkg-ref/@version='$version'
  and welcome/@file='welcome.rtf' and conclusion/@file='conclusion.rtf']"
check_xml "$component/PackageInfo" "/pkg-info[
  @install-location='/Applications' and @version='$version' and @identifier='local.halan.Recorte.pkg'
  and not(relocate/bundle) and upgrade-bundle/bundle and bundle-version/bundle]"
/usr/sbin/installer -showChoicesXML -pkg "$package" > "$work/choices.plist" || { cat "$work/choices.plist"; fail "Installer"; }
plutil -lint -s "$work/choices.plist"
check_xml "$work/choices.plist" "//dict[key[.='choiceIdentifier']/following-sibling::*[1]='app' and key[.='choiceIsSelected']/following-sibling::*[1]='1' and contains(array/string, '#App.pkg')]"
for catalog in Resources/*.lproj; do
  locale=${catalog:t:r}
  for page in welcome conclusion; do
    expected=$(plutil -extract "$page" raw "Installer/$locale.strings")
    actual=$(textutil -convert txt -stdout "$product/Resources/$locale.lproj/$page.rtf")
    [[ -n "$expected" && "$expected" == "$actual" ]] || fail "$locale $page"
  done
done
"$app/Contents/MacOS/Recorte" -AppleLanguages '(pt-BR)' --test
