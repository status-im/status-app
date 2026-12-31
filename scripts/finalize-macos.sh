#!/usr/bin/env bash
# Turns the app bundle of `make bundle-macos` into the signed disk image.
set -eo pipefail

[[ $(uname) != 'Darwin' ]] && { echo 'This only works on macOS.' >&2; exit 1; }
[[ $# -ne 2 ]] && { echo 'finalize-macos.sh <app_bundle> <output_dmg>' >&2; exit 1; }

BUNDLE="${1}"
DMG="${2}"
[[ ! -d "${BUNDLE}/Contents/MacOS" ]] && { echo "Not an app bundle: ${BUNDLE}" >&2; exit 1; }

SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "${SCRIPTS}")"
ENTITLEMENTS="${ENTITLEMENTS:-${REPO}/resources/Entitlements.plist}"
DMGBUILD="${DMGBUILD:-nix run ${REPO}#dmgbuild --}"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

# Signs the app again, with the application identifier of MACOS_PROVISIONING_PROFILE.
# The data-protection keychain ("Stay logged in") refuses an app that has none.
function sign_with_profile() {
    local profile="${WORK}/profile.plist" entitlements="${WORK}/entitlements.plist" app_id team_id

    # Not `security cms -D`: it needs a default keychain, which the user of a CI agent may lack.
    openssl smime -inform der -verify -noverify -in "${MACOS_PROVISIONING_PROFILE}" -out "${profile}"
    app_id="$(plutil -extract 'Entitlements.com\.apple\.application-identifier' raw "${profile}")"
    team_id="$(plutil -extract 'Entitlements.com\.apple\.developer\.team-identifier' raw "${profile}")"

    # macOS kills an app at launch if its profile is for another app or another certificate.
    if [[ "${app_id}" != "${team_id}.$(plutil -extract CFBundleIdentifier raw "${BUNDLE}/Contents/Info.plist")" ]]; then
        echo "${MACOS_PROVISIONING_PROFILE} is for ${app_id}, not for this app." >&2
        exit 1
    fi
    codesign --display --extract-certificates="${WORK}/signer" "${BUNDLE}"
    if [[ ! -s "${WORK}/signer0" ]] || ! plutil -extract DeveloperCertificates xml1 -o - "${profile}" \
        | tr -d '[:space:]' | grep -qF "$(base64 -i "${WORK}/signer0")"; then
        echo "${MACOS_PROVISIONING_PROFILE} does not list the certificate of ${MACOS_CODESIGN_IDENT}." >&2
        exit 1
    fi

    cp "${ENTITLEMENTS}" "${entitlements}"
    plutil -insert 'com\.apple\.application-identifier' -string "${app_id}" "${entitlements}"
    plutil -insert 'com\.apple\.developer\.team-identifier' -string "${team_id}" "${entitlements}"
    plutil -insert keychain-access-groups -json "[\"${app_id}\"]" "${entitlements}"

    cp "${MACOS_PROVISIONING_PROFILE}" "${BUNDLE}/Contents/embedded.provisionprofile"
    # Only the app: its helpers have no profile, and macOS kills what claims an identifier without one.
    MACOS_CODESIGN_DEEP=false "${SCRIPTS}/sign-macos-pkg.sh" "${BUNDLE}" "${MACOS_CODESIGN_IDENT}" \
        --entitlements "${entitlements}"
}

"${SCRIPTS}/write-build-config.sh" "${BUNDLE}/Contents/Resources/build-config.json"

xattr -cr "${BUNDLE}"

if [[ -n "${MACOS_CODESIGN_IDENT}" ]]; then
    "${SCRIPTS}/sign-macos-pkg.sh" "${BUNDLE}" "${MACOS_CODESIGN_IDENT}" \
        --entitlements "${ENTITLEMENTS}"
    if [[ -n "${MACOS_PROVISIONING_PROFILE}" ]]; then
        sign_with_profile
    fi
else
    codesign --force --deep --sign - "${BUNDLE}"
    codesign --verify --strict=all --deep "${BUNDLE}"
fi

mkdir -p "$(dirname "${DMG}")"
rm -f "${DMG}"
${DMGBUILD} -s "${SCRIPTS}/dmg-settings.py" -D app="${BUNDLE}" 'Status' "${DMG}"

if [[ -n "${MACOS_CODESIGN_IDENT}" ]]; then
    "${SCRIPTS}/sign-macos-pkg.sh" "${DMG}" "${MACOS_CODESIGN_IDENT}"
fi
