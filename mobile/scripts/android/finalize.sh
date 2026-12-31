#!/usr/bin/env bash
# Adds build-config.json to an APK or an app bundle (AAB) and signs it again.
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <input.apk|input.aab> <output>" >&2
  exit 1
fi

INPUT="$1"
OUTPUT="$2"
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
# A bundle keeps the app's files in its base module.
ASSET=assets/build-config.json
if [[ "${INPUT}" == *.aab ]]; then
  ASSET="base/${ASSET}"
fi

: "${STATUS_APP_KEYSTORE_PATH:?}" "${STATUS_APP_KEYSTORE_PASSWORD:?}"
: "${STATUS_APP_KEY_ALIAS:?}" "${STATUS_APP_KEY_PASSWORD:?}"

if [[ -n "${ANDROID_SDK_ROOT:-}" ]]; then
  BUILD_TOOLS="$(find "${ANDROID_SDK_ROOT}/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n1)"
  PATH="${BUILD_TOOLS}:${PATH}"
fi

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
APP="${WORK}/app.${INPUT##*.}"
cp "${INPUT}" "${APP}"

mkdir -p "$(dirname "${WORK}/${ASSET}")"
"${REPO}/scripts/write-build-config.sh" "${WORK}/${ASSET}"
(cd "${WORK}" && zip -qX "${APP}" "${ASSET}")

mkdir -p "$(dirname "${OUTPUT}")"
if [[ "${INPUT}" == *.aab ]]; then
  # jarsigner would keep the first signature next to its own.
  zip -qd "${APP}" META-INF/MANIFEST.MF 'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/*.DSA' 'META-INF/*.EC'
  jarsigner -keystore "${STATUS_APP_KEYSTORE_PATH}" -storepass:env STATUS_APP_KEYSTORE_PASSWORD \
    -keypass:env STATUS_APP_KEY_PASSWORD -signedjar "${OUTPUT}" "${APP}" "${STATUS_APP_KEY_ALIAS}"
else
  apksigner sign \
    --ks "${STATUS_APP_KEYSTORE_PATH}" --ks-pass env:STATUS_APP_KEYSTORE_PASSWORD \
    --ks-key-alias "${STATUS_APP_KEY_ALIAS}" --key-pass env:STATUS_APP_KEY_PASSWORD \
    --out "${OUTPUT}" "${APP}"
  rm -f "${OUTPUT}.idsig"
  apksigner verify "${OUTPUT}"
fi
