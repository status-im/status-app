#!/usr/bin/env bash
# Publishes the CI image NAME unless its tag is already in the registry.
# Reads GITHUB_TOKEN and GITHUB_ACTOR.
set -euo pipefail

NAME="$1"
image="$(ci/build-image.sh --image "$NAME")"
echo "$GITHUB_TOKEN" | docker login ghcr.io --username "$GITHUB_ACTOR" --password-stdin
# Only a missing tag leads to a build; any other answer fails the job.
if answer="$(docker manifest inspect "$image" 2>&1 >/dev/null)"; then
  echo "$image is already published"
  exit 0
elif [[ "$answer" != *"manifest unknown"* ]]; then
  echo "::error::The registry could not be asked about $image: $answer"
  exit 1
fi
ci/build-image.sh "$NAME"
ci/build-image.sh --check "$NAME"
docker push "$image"
