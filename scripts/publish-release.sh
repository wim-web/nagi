#!/bin/bash
set -euo pipefail

app="$1"
name=$(basename "$app" .app)
asset="${app%.app}.zip"
plist="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
commit=$(plutil -extract ReleaseCommit raw "$plist")
tag="v$version"

if [ "$commit" != "${GITHUB_SHA:?Missing GITHUB_SHA}" ] || [ "$commit" != "$(git rev-parse HEAD)" ]; then
  echo "The release commit must match the push and the checkout." >&2
  exit 1
fi

releases=$(gh api --paginate 'repos/{owner}/{repo}/releases?per_page=100' --jq \
  '.[] | select(.prerelease == false) | [.tag_name, .target_commitish, .draft, (.immutable // false)] | @tsv')
status=missing
previous=
latest=true
diverged=false
while IFS=$'\t' read -r released_tag target draft immutable; do
  [ -n "$released_tag" ] || continue
  released_commit=$(git rev-parse --verify "refs/tags/$released_tag^{commit}" 2>/dev/null) || released_commit=
  if [ "$released_tag" = "$tag" ]; then
    if [ "$draft" = true ] && [ -z "$released_commit" ]; then
      released_commit="$target"
    fi
    if [ "$released_commit" != "$commit" ]; then
      echo "Release $tag targets a different commit." >&2
      exit 1
    fi
    status=published
    if [ "$draft" = true ]; then
      status=draft
    fi
    if [ "$immutable" = true ]; then
      uploaded=$(gh release view "$tag" --json assets --jq '.assets[] | select(.state == "uploaded") | .name')
      if grep -Fxq "$(basename "$asset")" <<< "$uploaded"; then
        exit 0
      fi
      echo "Immutable release $tag is missing $(basename "$asset")." >&2
      exit 1
    fi
    continue
  fi
  [ "$draft" = false ] && [ -n "$released_commit" ] && [ "$released_commit" != "$commit" ] || continue
  if git merge-base --is-ancestor "$released_commit" "$commit"; then
    if [ -z "$previous" ] || git merge-base --is-ancestor "$previous" "$released_commit"; then
      previous="$released_commit"
    fi
  elif git merge-base --is-ancestor "$commit" "$released_commit"; then
    latest=false
  else
    diverged=true
  fi
done <<< "$releases"

ditto -c -k --keepParent --norsrc "$app" "$asset"
if [ "$status" = missing ]; then
  range="$commit"
  if [ -n "$previous" ]; then
    range="$previous..$commit"
  fi
  git log --no-show-signature --format='- %s' "$range" | \
    gh release create "$tag" --draft --target "$commit" --title "$name $version" --notes-file -
fi

gh release upload "$tag" "$asset" --clobber
if [ "$status" != published ]; then
  if [ "$latest" = true ] && [ "$diverged" = true ]; then
    main=$(gh api 'repos/{owner}/{repo}/git/ref/heads/main' --jq '.object.sha')
    if [ "$commit" != "$main" ]; then
      latest=false
    fi
  fi
  gh release edit "$tag" --draft=false --latest="$latest"
fi
