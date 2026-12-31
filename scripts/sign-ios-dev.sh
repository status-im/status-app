#!/usr/bin/env bash

# Signs an unsigned iOS .ipa (the artifact of the "CI ios" workflow) with your Apple
# Development certificate. The result installs only on devices registered in the team.
#
# Requires Xcode signed in to the team. Xcode creates missing provisioning profiles.

set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
    echo "Usage: $(basename "$0") <unsigned.ipa> [signed.ipa]" >&2
    exit 1
fi

[[ -f "$1" ]] || { echo "File not found: $1" >&2; exit 1; }
SIGNED=${2:-${1%.ipa}-signed.ipa}
[[ ! -e "${SIGNED}" ]] || { echo "Output already exists: ${SIGNED}" >&2; exit 1; }

IPA=$(realpath "$1")
OUT="$(realpath "$(dirname "${SIGNED}")")/$(basename "${SIGNED}")"
TEAM_ID=${DEVELOPMENT_TEAM:-8B5X2M6H2Y}
MOBILE_DIR=$(realpath "$(dirname "$0")/../mobile")
IOS_DIR="${MOBILE_DIR}/ios"

WORK=$(mktemp -d)
trap 'rm -rf "${WORK}"' EXIT

unzip -q "${IPA}" -d "${WORK}/ipa"
APP=$(echo "${WORK}"/ipa/Payload/*.app)
[[ -d "${APP}" ]] || { echo "No app inside ${IPA}" >&2; exit 1; }

# Xcode builds the share extension as a stub under the bundle's id, to get its profile, entitlements and certificate.
sign_bundle() {
    local bundle="$1" entitlements="$2" id stub dir identity
    id=$(plutil -extract CFBundleIdentifier raw "${bundle}/Info.plist")
    dir="${WORK}/stub-${id}"
    stub="${dir}/Release-iphoneos/StatusShareExtension.appex"

    echo "### Getting a provisioning profile for ${id}..."
    if ! xcodebuild -project "${IOS_DIR}/shareExtension/ShareExtension.xcodeproj" \
            -target StatusShareExtension -configuration Release -sdk iphoneos -arch arm64 \
            -allowProvisioningUpdates \
            SYMROOT="${dir}" OBJROOT="${dir}" \
            PRODUCT_BUNDLE_IDENTIFIER="${id}" DEVELOPMENT_TEAM="${TEAM_ID}" \
            CODE_SIGN_ENTITLEMENTS="${entitlements}" build > "${WORK}/xcodebuild.log" 2>&1; then
        grep "error:" "${WORK}/xcodebuild.log" >&2 || tail -20 "${WORK}/xcodebuild.log" >&2
        exit 1
    fi

    cp "${stub}/embedded.mobileprovision" "${bundle}/"
    if ! codesign -d --entitlements "${dir}/entitlements.plist" --xml "${stub}" 2>/dev/null ||
            ! identity=$("${MOBILE_DIR}/scripts/ios/signingIdentity.sh" "${stub}"); then
        echo "Could not read the signature of ${stub}" >&2
        exit 1
    fi

    for framework in "${bundle}"/Frameworks/*; do
        [[ -e "${framework}" ]] || continue
        codesign --force --sign "${identity}" "${framework}"
    done
    codesign --force --sign "${identity}" \
        --entitlements "${dir}/entitlements.plist" "${bundle}"
}

# Nested bundles first: the app's signature seals them.
for appex in "${APP}"/PlugIns/*.appex; do
    [[ -e "${appex}" ]] || continue
    if [[ "$(basename "${appex}")" != "StatusShareExtension.appex" ]]; then
        echo "No entitlements known for $(basename "${appex}"), add them to $(basename "$0")" >&2
        exit 1
    fi
    sign_bundle "${appex}" "${IOS_DIR}/shareExtension/ShareExtension.entitlements"
done
sign_bundle "${APP}" "${IOS_DIR}/Status.entitlements"

echo "### Verifying..."
codesign --verify --deep --strict "${APP}"

(cd "${WORK}/ipa" && zip -qry "${OUT}" Payload)
echo "### Done: ${OUT}"
