#!/bin/zsh
# Keep optional tools out of the app, SwiftPM graph and system PATH.
set -euo pipefail
cd "${0:A:h:h}"
mkdir -p .build/dev-tools
cd .build/dev-tools
fetch_tool() {
  local name=$1 repo=$2 id=$3 digest=$4
  if [[ ! -f "$name.zip" || "$(shasum -a 256 "$name.zip" | cut -d' ' -f1)" != "$digest" ]]; then
    gh api -H 'Accept: application/octet-stream' "repos/$repo/releases/assets/$id" > "$name.zip"
  fi
  echo "$digest  $name.zip" | shasum -a 256 -c -
  unzip -p "$name.zip" "$name" > "$name.new"
  if [[ $name == periphery ]]; then
    unzip -o "$name.zip" libIndexStore.dylib
  fi
  chmod 755 "$name.new"
  mv "$name.new" "$name"
  "$PWD/$name" version
}
fetch_tool swiftlint realm/SwiftLint 524187565 c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0
fetch_tool periphery peripheryapp/periphery 489291944 07d4e286e31dd79164df39097e0b59f533c94badbe18158464a455ea88a166d7
