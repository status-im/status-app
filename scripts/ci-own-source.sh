#!/usr/bin/env bash
# Fails unless the tests and the build of a manual run are from this repository
# and not from a fork. The benchmark is to run on our own machine, and that
# machine must not run code from a fork.
#
#   REF=<branch, tag or commit of the tests> RUN_ID=<run that uploaded the build> ci-own-source.sh
set -euo pipefail

: "${REF:?}" "${RUN_ID:?}" "${GITHUB_REPOSITORY:?}"
api="repos/$GITHUB_REPOSITORY"

fail() {
    echo "::error::$1 The benchmark takes only code of $GITHUB_REPOSITORY, not of a fork."
    exit 1
}

# A branch or a tag here. The refs of pull requests (refs/pull/...) do not count: they hold the commits of forks.
branch_or_tag() {
    # These characters cannot be in a ref name, and git ls-remote reads them as a pattern.
    case "$REF" in *[*?[\\]*) return 1 ;; esac
    [ -n "$(git ls-remote "https://github.com/$GITHUB_REPOSITORY.git" "refs/heads/$REF" "refs/tags/$REF")" ]
}

# The tip of a branch here, or a commit of the default branch. GitHub also serves the commits of forks by their hash.
own_commit() {
    local sha default
    [[ $REF =~ ^[0-9a-f]{7,40}$ ]] || return 1
    sha=$(gh api "$api/commits/$REF" --jq .sha 2> /dev/null) || return 1
    [ "$(gh api "$api/commits/$sha/branches-where-head" --jq length)" = 0 ] || return 0
    default=$(gh api "$api" --jq .default_branch)
    [ "$(gh api "$api/compare/$sha...$default" --jq .behind_by)" = 0 ]
}

if ! branch_or_tag && ! own_commit; then
    fail "'$REF' is not a branch or a tag of this repository, the tip of a branch, or a commit of the default branch."
fi
echo "tests: $REF"

build=$(gh api "$api/actions/runs/$RUN_ID" --jq '.head_repository.full_name')
if [ "${build,,}" != "${GITHUB_REPOSITORY,,}" ]; then
    fail "The build of run $RUN_ID is from $build."
fi
echo "build: run $RUN_ID of $build"
