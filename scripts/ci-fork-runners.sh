#!/usr/bin/env bash
# Fails when a workflow file names a runner that is not on the list below, or
# calls a workflow of another repository, where the runner cannot be read.
# The fork-runners workflow runs it for a pull request from a fork: our own
# machines must not run code from a fork.
#
#   ci-fork-runners.sh                the files pull request $PR changes, read through the API
#   ci-fork-runners.sh <file>...      these local files
#
# It reads the files as text and misses a runner hidden behind YAML anchors or
# odd spelling: it helps the person who approves the run, it is not a lock.
set -euo pipefail

# The GitHub-hosted runners the workflows of a pull request use.
allowed=' ubuntu-24.04 ubuntu-latest macos-26 windows-2022 '

bad=0

report() { # <file> <line number> <message>
    echo "::error file=$1,line=$2::$3"
    bad=1
}

check() { # <file name>, the file on stdin
    local name=$1 number=0 line value
    while IFS= read -r line || [ -n "$line" ]; do
        number=$((number + 1))
        line=${line%$'\r'}
        if [[ $line =~ ^[[:space:]-]*[\"\']?runs-on[\"\']?[[:space:]]*:(.*)$ ]]; then
            value=${BASH_REMATCH[1]}
            # A YAML comment starts with " #".
            value=${value%%[[:space:]]#*}
            value=$(printf '%s' "$value" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
            if [[ $value =~ ^\$\{\{[[:space:]]*fromJSON\(\'\{([^}]*)\}\'\)\[[a-z.-]+\][[:space:]]*\}\}$ ]]; then
                # A choice between named runners, as e2e.yml has: every one of them has to be on the list.
                value=$(printf '%s' "${BASH_REMATCH[1]}" | tr ',' '\n' | sed -E 's/^[^:]*:[[:space:]]*//' | tr -d '"' | tr '\n' ' ')
            else
                value=$(printf '%s' "$value" | tr -d "\"'")
                # One name, or anything else as one word that is not on the list.
                value=${value// /_}
            fi
            [ -n "$value" ] || value='a-list-or-a-group'
            for label in $value; do
                if [[ $allowed != *" $label "* ]]; then
                    report "$name" "$number" "runner '$label' is not one of:$allowed"
                fi
            done
        elif [[ $line =~ ^[[:space:]-]*[\"\']?uses[\"\']?[[:space:]]*:[[:space:]]*[\"\']?([^[:space:]\"\'#]+) ]]; then
            value=${BASH_REMATCH[1]}
            if [[ $value == */.github/workflows/* && $value != ./* ]]; then
                report "$name" "$number" "workflow of another repository: $value"
            fi
        fi
    done
}

if [ $# -gt 0 ]; then
    for file in "$@"; do
        check "$file" < "$file"
    done
else
    : "${PR:?}" "${HEAD_REPO:?}" "${HEAD_SHA:?}" "${GITHUB_REPOSITORY:?}"
    files=$(gh api "repos/$GITHUB_REPOSITORY/pulls/$PR/files" --paginate \
        --jq '.[] | select(.status != "removed") | .filename' |
        grep -E '^\.github/.*\.ya?ml$' || true)
    while IFS= read -r file; do
        [ -n "$file" ] || continue
        echo "reading $file"
        check "$file" < <(gh api "repos/$HEAD_REPO/contents/$file?ref=$HEAD_SHA" \
            -H 'Accept: application/vnd.github.raw')
    done <<< "$files"
fi

if [ "$bad" = 1 ]; then
    echo "This pull request changes which machines its jobs run on. Read the files above before you approve its workflows."
    exit 1
fi
echo "Only GitHub-hosted runners."
