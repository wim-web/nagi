#!/bin/bash
set -euo pipefail

app="$1"
plist="$app/Contents/Info.plist"

revision=$(git show -s --no-show-signature --format='%H %ct %cd' --date=format:%Y.%m.%d HEAD 2>/dev/null) || revision=
read -r commit time date <<< "$revision"
signing_dir="${RELEASE_SIGNING_DIR:-}"
if [ -n "$signing_dir" ] && { [ -z "$commit" ] || [ "$commit" != "${GITHUB_SHA:-}" ]; }; then
  echo "Release signing requires GITHUB_SHA to match HEAD." >&2
  exit 1
fi

if [ -n "$commit" ]; then
  version="$date-${commit:0:7}"
  plutil -replace CFBundleShortVersionString -string "$version" "$plist"
  plutil -replace CFBundleVersion -string "$time" "$plist"
  plutil -insert ReleaseCommit -string "$commit" "$plist"
  plutil -insert ReleaseCommitTime -integer "$time" "$plist"
fi

if [ -z "$signing_dir" ]; then
  codesign --force --sign - --timestamp=none "$app"
  codesign --verify --strict --deep --verbose=2 "$app"
  exit
fi

fingerprint=$(cat Resources/release-signer.txt)
if [[ ! "$fingerprint" =~ ^[0-9A-F]{40}$ ]]; then
  echo "Resources/release-signer.txt must contain an uppercase SHA-1 certificate fingerprint." >&2
  exit 1
fi
plutil -insert ReleaseSigner -string "$fingerprint" "$plist"
printf '{"version":"%s","commit":"%s","time":%s}\n' "$version" "$commit" "$time" > "$app/Contents/Resources/release.json"

bundle_id=$(plutil -extract CFBundleIdentifier raw "$plist")
requirement="identifier \"$bundle_id\" and certificate leaf = H\"$fingerprint\""
requirement_file=$(mktemp "${TMPDIR:-/tmp}/release-requirement.XXXXXXXX")
trap 'rm -f "$requirement_file"' EXIT
csreq -r "=$requirement" -b "$requirement_file"

"${RCODESIGN:?Set RCODESIGN to the release signing tool}" --config-file /dev/null sign \
  --timestamp-url none --code-signature-flags runtime \
  --p12-file "$signing_dir/identity.p12" \
  --p12-password-file "$signing_dir/password" \
  --code-requirements-file "$requirement_file" "$app"
codesign --verify --strict --deep --verbose=2 "-R=$requirement" "$app"
