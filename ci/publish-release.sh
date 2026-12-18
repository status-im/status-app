#!/usr/bin/env bash
# Adds files to the draft of a GitHub release, and creates the draft if there is none.
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo 'publish-release.sh <tag> <file>...' >&2
  exit 1
fi

export GH_REPO=status-im/status-app
TAG="$1"
shift

if ! STATE="$(gh release view "${TAG}" --json isDraft --jq 'if .isDraft then "draft" else "published" end')"; then
  gh release create "${TAG}" --draft --verify-tag --title "${TAG}" --generate-notes
elif [[ "${STATE}" != draft ]]; then
  echo "ERROR: release ${TAG} is already published" >&2
  exit 1
fi
gh release upload "${TAG}" --clobber "$@"
