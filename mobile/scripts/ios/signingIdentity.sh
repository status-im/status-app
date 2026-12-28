#!/usr/bin/env bash
# Prints the SHA-1 of the certificate that signed <bundle>. A name like "Apple Development"
# is ambiguous with several certificates in the keychain, and codesign refuses it.
set -eo pipefail

BUNDLE=${1:?usage: signingIdentity.sh <signed bundle>}
CERTS=$(mktemp -d)
trap 'rm -rf "$CERTS"' EXIT

codesign -d --extract-certificates="$CERTS/cert" "$BUNDLE" 2>/dev/null
openssl x509 -inform DER -in "$CERTS/cert0" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g'
