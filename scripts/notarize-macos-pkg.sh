#!/usr/bin/env bash
set -eof pipefail

[[ $(uname) != 'Darwin' ]] && { echo 'This only works on macOS.' >&2; exit 1; }
[[ $# -ne 1 ]] && { echo 'notarize-macos-pkg.sh <bundle_to_notarize>' >&2; exit 1; }

# Credential necessary for the upload.
[[ -z "${APP_STORE_CONNECT_API_KEY_PATH}" ]] && { echo -e "Missing env variable: APP_STORE_CONNECT_API_KEY_PATH" 1>&2; exit 1; }

# Path to MacOS bundle created by XCode.
BUNDLE_PATH="${1}"
# Notarization request check timeout.
CHECK_TIMEOUT="${CHECK_TIMEOUT:-10m}"
# Xcode notarization log file paths
NOTARIZATION_ERR_LOG="${NOTARIZATION_ERR_LOG:-${PWD}/notarization.out.log}"
NOTARIZATION_OUT_LOG="${NOTARIZATION_OUT_LOG:-${PWD}/notarization.err.log}"

function show_notarization_logs() {
    echo "FAILURE!"
    echo "STDERR:"
    cat "${NOTARIZATION_ERR_LOG}"
    echo "STDOUT:"
    cat "${NOTARIZATION_OUT_LOG}"
}
trap show_notarization_logs ERR

# fastlane keeps the App Store Connect key and its IDs in one JSON file, notarytool takes them apart.
API_KEY_FILE="$(mktemp)"
trap 'rm -f "${API_KEY_FILE}"' EXIT
jq -er '.key' "${APP_STORE_CONNECT_API_KEY_PATH}" > "${API_KEY_FILE}"
API_KEY_ID="$(jq -er '.key_id' "${APP_STORE_CONNECT_API_KEY_PATH}")"
API_KEY_ISSUER="$(jq -er '.issuer_id' "${APP_STORE_CONNECT_API_KEY_PATH}")"

function xcrun_notarytool() {
    # STDERR goes to /dev/null so we can capture just the JSON.
    xcrun notarytool "${@}" \
        --key "${API_KEY_FILE}" \
        --key-id "${API_KEY_ID}" \
        --issuer "${API_KEY_ISSUER}" \
        --output-format "json" \
         > >(tee -a "${NOTARIZATION_OUT_LOG}") \
        2> >(tee -a "${NOTARIZATION_ERR_LOG}" >/dev/null)
}

# Submit app for notarization. Should take 5-10 minutes.
echo -e "\n### Creating Notarization Request..."
OUT=$(xcrun_notarytool submit --wait --timeout "${CHECK_TIMEOUT}" "${BUNDLE_PATH}")
# Necessary to track notarization request progress.
REQUEST_UUID=$(echo "${OUT}" | jq -r '.id')

if [[ -z "${REQUEST_UUID}" ]] || [[ "${REQUEST_UUID}" == "null" ]]; then
    echo "\n!!! FAILURE: No notarization request UUID found." >&1
    echo "Full output:"
    echo "${OUT}"
    exit 1
fi
echo -e "\n### Request ID: ${REQUEST_UUID}"

# Check notarization ticket status.
echo -e "\n### Checking Notarization Status..."
if $(echo "${OUT}" | jq -er '.status == "Accepted"'); then
    echo -e "\n### Successful Notarization"
else
    echo -e "\n!!! Notariztion Error"
    echo "${OUT}" >&2
    exit 1
fi

# Optional but preferrable to attach the ticket to the bundle.
echo -e "\n### Stapling Notarization Ticket..."
xcrun stapler staple "${BUNDLE_PATH}"

echo -e "\n### Validating Signature and Notarization..."
spctl --verbose=2 \
    --assess --type open \
    --context context:primary-signature \
    "${BUNDLE_PATH}"

exit $?
