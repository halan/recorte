#!/bin/zsh
# Read-only delivery check. Always query the remote, even after a recent fetch.
set -eu
cd "${0:A:h:h}"

branch=$(git branch --show-current)
head_sha=$(git rev-parse --verify HEAD)
changes=$(git status --porcelain --untracked-files=all)
origin=$(git remote get-url origin)
echo "Local ${branch:-detached} $head_sha"
if [[ -n "$changes" ]]; then
  echo "The working tree contains pending changes. Run git status." >&2
fi

if result=$(git ls-remote --exit-code origin refs/heads/main 2>/dev/null); then
  main_sha=${result%%[[:space:]]*}
elif [[ "${origin%.git}" == https://github.com/halan/recorte ||
        "${origin%.git}" == git@github.com:halan/recorte ]] && command -v gh >/dev/null; then
  main_sha=$(gh api repos/halan/recorte/git/ref/heads/main --jq .object.sha) || exit 2
else
  echo "Cannot verify origin/main. Check connectivity and Git access." >&2
  exit 2
fi

echo "Remote main $main_sha"
if [[ "$branch" != main || "$head_sha" != "$main_sha" || -n "$changes" ]]; then
  echo "Synchronization incomplete." >&2
  exit 1
fi
echo "Recorte $(git show HEAD:VERSION) is synchronized with main."
