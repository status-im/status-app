#!/usr/bin/env bash
# Writes build-config.json (src/build_config.nim) from the STATUS_BUILD_* environment variables.
set -eo pipefail

[[ $# -ne 1 ]] && { echo 'write-build-config.sh <output_file>' >&2; exit 1; }

OUTPUT="${1}"

# PLACEHOLDER stands in for a credential that is not issued yet, so that signing can be tested.
if [[ "${PUBLISH}" == 'true' ]] && env | grep -q '^STATUS_BUILD_.*=PLACEHOLDER$'; then
    echo 'A build with placeholder credentials cannot be published.' >&2
    exit 1
fi

jq -n -S 'env | with_entries(
    select((.key | startswith("STATUS_BUILD_")) and .value != "" and .value != "PLACEHOLDER")
    | .key |= ltrimstr("STATUS_BUILD_"))' > "${OUTPUT}"
chmod 644 "${OUTPUT}"
echo "Wrote $(jq length "${OUTPUT}") values to ${OUTPUT}"
