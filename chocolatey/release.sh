#!/usr/bin/env bash
# The Chocolatey side of a public release.
#   plan <tag> <repository>  prints version, url, checksum and status (key=value): the release's
#                            installer, and what the Chocolatey feed already holds of the version
#                            ("absent", or its status, Submitted or Approved for instance).
#   push <nupkg> <version>   sends a tested package, unless the feed already holds the version:
#                            a version still in moderation would be replaced and its review
#                            started over. The API key is read from CHOCOLATEY_API_KEY.
set -euo pipefail

readonly PACKAGE_ID=bloodborne-legendary-run
readonly FEED=https://community.chocolatey.org/api/v2
readonly PUSH_URL=https://push.chocolatey.org/api/v2/package/
# The release is published with its installer attached; the retries only absorb a late asset.
readonly INSTALLER_ATTEMPTS=10
readonly INSTALLER_RETRY_SECONDS=30

fail() {
  echo "$1" >&2
  exit 1
}

feed_status() {
  local version=$1 body code status
  body=$(mktemp)
  code=$(curl -sS -o "$body" -w '%{http_code}' \
    "$FEED/Packages(Id='$PACKAGE_ID',Version='$version')")
  case $code in
    200)
      status=$(grep -o '<d:PackageStatus>[^<]*' "$body" | cut -d '>' -f 2 || true)
      echo "${status:-present}"
      ;;
    404) echo absent ;;
    *) fail "The Chocolatey feed answered HTTP $code for $PACKAGE_ID $version." ;;
  esac
}

release_installer() {
  local repository=$1 tag=$2 asset=$3
  gh api "repos/$repository/releases/tags/$tag" --jq "
    select((.draft | not) and (.prerelease | not)) | .assets[]
    | select(.name == \"$asset\" and .state == \"uploaded\")
    | [.browser_download_url, .digest] | @tsv"
}

plan() {
  local tag=$1 repository=$2 version asset found attempt url checksum status
  [[ $tag =~ ^v([0-9]+\.[0-9]+\.[0-9]+)$ ]] || fail "Unexpected release tag: '$tag'."
  version=${BASH_REMATCH[1]}
  asset="Bloodborne-Legendary-Run-$version-windows-setup.exe"
  local url_pattern="^(https://github\.com/$repository/releases/download/$tag/$asset)"
  for ((attempt = 1; ; attempt++)); do
    found=$(release_installer "$repository" "$tag" "$asset" || true)
    [[ $found =~ $url_pattern$'\t'sha256:([0-9a-f]{64})$ ]] && break
    ((attempt < INSTALLER_ATTEMPTS)) || fail "No published release $tag carries $asset."
    sleep "$INSTALLER_RETRY_SECONDS"
  done
  url=${BASH_REMATCH[1]}
  checksum=${BASH_REMATCH[2]}
  status=$(feed_status "$version")
  printf 'version=%s\nurl=%s\nchecksum=%s\nstatus=%s\n' "$version" "$url" "$checksum" "$status"
}

push() {
  local nupkg=$1 version=$2 status response code
  [[ -f $nupkg ]] || fail "No package at '$nupkg'."
  status=$(feed_status "$version")
  if [[ $status != absent ]]; then
    echo "Chocolatey already holds $PACKAGE_ID $version ($status): nothing sent."
    return
  fi
  [[ -n ${CHOCOLATEY_API_KEY:-} ]] || fail "CHOCOLATEY_API_KEY is not set."
  response=$(mktemp)
  # The key goes through stdin, never on a command line.
  code=$(printf 'X-NuGet-ApiKey: %s\n' "$CHOCOLATEY_API_KEY" |
    curl -sS -X PUT -H @- -F "package=@$nupkg;type=application/octet-stream" \
      -o "$response" -w '%{http_code}' "$PUSH_URL")
  cat "$response"
  echo
  [[ $code == 201 || $code == 202 ]] || fail "Chocolatey refused $PACKAGE_ID $version: HTTP $code."
}

case ${1:-} in
  plan) [[ $# -eq 3 ]] || fail "Usage: $0 plan <tag> <repository>"; plan "$2" "$3" ;;
  push) [[ $# -eq 3 ]] || fail "Usage: $0 push <nupkg> <version>"; push "$2" "$3" ;;
  *) fail "Usage: $0 plan <tag> <repository> | push <nupkg> <version>" ;;
esac
