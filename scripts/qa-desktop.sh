#!/bin/zsh
# Exercise the already signed synthetic harness, optionally for one language.
set -euo pipefail
cd "${0:A:h:h}"
qa="Artifacts/QA/Recorte UI Test.app"
codesign --verify --strict --deep "$qa"
requested="${1:-}"
if (( $# > 1 )) || [[ $# == 1 && ( "$requested" == */* || ! -d "Resources/$requested.lproj" ) ]]; then
  echo "Expected one supported language or no argument" >&2
  exit 2
fi
echo "Desktop QA will open windows and take focus. Press Ctrl-C to cancel." >&2
if [[ -t 0 ]]; then sleep 3; fi
# Use fresh folders so previous screenshots and optional media cannot enter this run.
root="$(mktemp -d Artifacts/QA-local.XXXXXX)"
echo "Local UI reports and synthetic images in $root"
for catalog in Resources/*.lproj; do
  language="${catalog##*/}"
  language="${language%.lproj}"
  [[ -z $requested || $language == "$requested" ]] || continue
  folder="$root/$language"
  mkdir "$folder"
  ditto "$qa" "$folder/Recorte UI Test.app"
  # Start transient popovers in a fresh process without other editors or panels.
  binary="$folder/Recorte UI Test.app/Contents/MacOS/Recorte"
  report="$folder/screen-tests.txt"
  "$binary" --suite collection -AppleLanguages "($language)"
  grep -Fx "Recorte $(cat VERSION) · $language · UI tests" "$report"
  grep -Fx "Suite collection" "$report"
  grep -Fx "Finished" "$report"
  mv "$report" "$folder/collection-tests.txt"
  "$binary" --collection-checked -AppleLanguages "($language)"
  grep -Fx "Recorte $(cat VERSION) · $language · UI tests" "$report"
  grep -Fx "Finished" "$report"
  if [[ $language == en ]]; then test -s "$folder/permission-placement.png"; fi
  for image in live-pin pixel-tools pixel-tools-compact batch-editor workflow-review pointer-options permission-screen-request permission-screen-pending permission-screen permission-accessibility permission-report permission-pending guided-tour recording recording-desktop recording-live recording-bar recording-paused recording-preview capture-countdown timer window-selection selection-default magnifier recording-controls panel editor image-editor editor-compact layers compare arrow-handles arrow-styles editor-shapes shape-pixelate shape-blur place-screenshot collection capture-details recognized-text settings-collection privacy privacy-indicator ai video-editor gap fit margin short-gap ruler-multiple ruler-object ruler-capture ruler-1x ruler-2x ruler-background text-gap-1x text-gap-2x text-contour-1x text-contour-2x ruler-settings settings-general settings-units settings-contour settings-colors settings-files settings-exceptions settings-shortcuts settings-capture settings-request settings-access settings-quick settings-editor settings-recording settings-previous-area settings-privacy settings-ai smart-selection smart-compact selection-card magnifier-card quick-preview preview-tab group-margin group-output \
      grid-thirds grid-golden grid-spiral grid-center grid-squares grid-diagonals ruler-golden ruler-golden-crop message-selection message-review message-join \
      message-output mask-hover mask-matches mask-blur mask-pixelate mask-batch mask-output; do
    test -s "$folder/$image.png"
  done
  grep -E '(skipped|unavailable)' "$report" || true
done
echo "Local desktop checks passed. Review the screenshots in $root."
