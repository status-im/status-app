#!/usr/bin/env bash
# Passes or fails the always-reporting check of an e2e suite.
# A skipped job that calls e2e.yml reports no "<job> / tests" check, so branch
# rules require this check instead.
# Usage: ci-e2e-result.sh <suite> <build result> <tests result>
set -euo pipefail

SUITE=$1
BUILD=$2
TESTS=$3

echo "$SUITE: build $BUILD, tests $TESTS, event $GITHUB_EVENT_NAME"
case "$BUILD/$TESTS" in
  success/success) exit 0 ;;
  # Nothing was built: a change in documentation only.
  skipped/skipped) exit 0 ;;
  # A push to master builds and does not run the suite.
  success/skipped) [ "$GITHUB_EVENT_NAME" = push ] && exit 0 ;;
esac
echo "::error::The $SUITE suite did not pass (build: $BUILD, tests: $TESTS)."
exit 1
