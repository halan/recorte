#!/bin/zsh
# Local builds keep the enclosing application directory in place. No TCC changes.
set -euo pipefail
cd "${0:A:h:h}"
root=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
[[ -n "$root" && -d "$root" ]] || exit 2
app="$root/Recorte.app"
action=$1
shift
inspect() { swift scripts/identity.swift "$app" "$@"; }
validate() {
  [[ -d "$1" && ! -L "$1" && -x "$1/Contents/MacOS/Recorte" ]] || return 1
  [[ $(plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist") == local.halan.Recorte.studio ]] || return 1
  codesign --verify --deep --strict "$1"
}
case $action in
  identity) inspect; exit ;;
  build|run|restore) ;;
  *) exit 2 ;;
esac
if [[ "${root:A}" != "${PWD:A}" ]]; then
  echo "Live builds and restores run only from $root. Use ./dev test in a linked worktree." >&2
  exit 2
fi
inspect --idle
mkdir -p Artifacts/Local
stage=$(mktemp -d Artifacts/Local/stage.XXXXXX)
# The template is created by this process and never points at the installed bundle.
trap 'rm -rf "$stage"' EXIT
candidate="$stage/Recorte.app"
if [[ $action == restore ]]; then
  [[ $# == 1 && $1 == backup.?????? && $1 != */* ]] || { echo 'Expected backup.XXXXXX'; exit 2; }
  ditto -x -k "Artifacts/Local/$1/Recorte.zip" "$stage"
else
  QA=0 RECORTE_BUILD_DIR="$stage" zsh build.sh "$@"
fi
validate "$candidate"
if [[ -e "$app" || -L "$app" ]]; then
  validate "$app"
  if [[ "$action" != restore ]]; then
    previous=$(codesign -d -r- "$app" 2>&1 | sed -n 's/^[#]* *designated => //p')
    [[ -n "$previous" ]] || exit 1
    if ! codesign --verify -R "$previous" "$candidate" 2>/dev/null; then
      echo 'The signing requirement changed. Screen access may need to be renewed.' >&2
      if ! codesign -dv "$app" 2>&1 | grep -F 'Signature=adhoc' >/dev/null; then
        echo 'Keep the existing signing identity using RECORTE_SIGN_IDENTITY.' >&2
        exit 1
      fi
    fi
  fi
  backup=$(mktemp -d Artifacts/Local/backup.XXXXXX)
  ditto -c -k --keepParent "$app" "$backup/Recorte.zip"
  unzip -tq "$backup/Recorte.zip"
  echo "Restore with ./dev restore ${backup:t}"
  inspect --idle
  if ! rsync -ac --delete "$candidate/" "$app/" || ! validate "$app"; then
    ditto -x -k "$backup/Recorte.zip" "$stage/rollback"
    rsync -ac --delete "$stage/rollback/Recorte.app/" "$app/"
    validate "$app"
    exit 1
  fi
else
  mv "$candidate" "$app"
fi
validate "$app"
if [[ $action == run ]]; then
  open "$app"
  inspect --running
fi
