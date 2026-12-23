#!/bin/zsh
set -eu
cd "$(dirname "$0")"
QA=1 zsh ./build.sh "$@"
echo "Harness built. Run zsh scripts/qa-desktop.sh explicitly for visible desktop checks."
