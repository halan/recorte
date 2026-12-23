#!/bin/zsh
# Local QA never launches the interactive desktop harness.
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p Artifacts
report=$(mktemp Artifacts/qa-summary.XXXXXX)
echo "QA summary: $report"
checks=("Documentation" "Swift tests and offscreen snapshots" "Signed release" "Translations" "Signed UI harness")
completed=0
summary() {
  local result=$1 i state
  for ((i=1; i<=${#checks}; i++)); do
    state=pending
    if (( i <= completed )); then state=passed
    elif (( i == completed + 1 && result != 0 )); then state=failed
    fi
    echo "$state • ${checks[i]}"
  done
  echo "pending • Interactive desktop (./dev desktop changed or ./dev desktop)"
}
finish() {
  local result=$?
  summary "$result" | tee "$report"
  if [[ -n $stage ]]; then rm -rf "$stage"; fi
}
stage=""
trap finish EXIT

./dev docs
completed=1
RECORTE_RENDER_COMPONENTS="$PWD/Artifacts/Visual/components" RECORTE_SNAPSHOTS=compare zsh unit.sh "$@"
completed=2
stage=$(mktemp -d Artifacts/qa-build.XXXXXX)
RECORTE_BUILD_DIR="$stage" zsh build.sh "$@"
app="$stage/Recorte.app"
codesign --verify --strict --deep "$app"
completed=3
for catalog in Resources/*.lproj; do
  language="${catalog##*/}"
  language="${language%.lproj}"
  result="$("$app/Contents/MacOS/Recorte" -AppleLanguages "($language)" --test)"
  printf '%s\n' "$result"
  grep -Fq "Localizable · $language ·" <<< "$result"
done

completed=4
RECORTE_TEST_BINARY="$app/Contents/MacOS/Recorte" BUILD_ONLY=1 zsh qa.sh "$@"
qa="Artifacts/QA/Recorte UI Test.app"
codesign --verify --strict --deep "$qa"
completed=5
