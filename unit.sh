#!/bin/zsh
set -eu
cd "$(dirname "$0")"
developer="$(xcode-select -p)"
testFlags=()
if [[ "$developer" == */CommandLineTools ]]; then
  # Standalone tools ship Swift Testing outside the default framework search path.
  root="$developer/Library/Developer"
  testFlags=(--disable-xctest --enable-swift-testing -Xswiftc "-F$root/Frameworks"
    -Xlinker "-F$root/Frameworks" -Xlinker -rpath -Xlinker "$root/Frameworks"
    -Xlinker -rpath -Xlinker "$root/usr/lib")
fi
swift test "${testFlags[@]}" "$@"
