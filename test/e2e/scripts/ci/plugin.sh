#!/bin/bash
# Downloads the inspector plugin for this system from the release of
# status-qml-inspector that inspector/versions.env names.
# usage: plugin.sh <output directory>
# Result: <output directory>/plugins/generic/
set -euo pipefail

inspector=$(CDPATH= cd -- "$(dirname "$0")/../inspector" && pwd)
release=$(sed -n 's/^PLUGIN_RELEASE=//p' "$inspector/versions.env")
qt_version=$(sed -n 's/^QT_VERSION=//p' "$inspector/versions.env")
case "$(uname -s)" in
    Linux) asset="linux-x86_64.so" file=libqmlinspector.so ;;
    Darwin) asset="macos-arm64.dylib" file=libqmlinspector.dylib ;;
    *) asset="windows-x86_64.dll" file=qmlinspector.dll ;;
esac
asset="qmlinspector-qt$qt_version-$asset"
# The plugin fits one Qt version: a release has a file for each version it was built for.
sum=$(awk -v name="$asset" '$2 == name { print $1 }' "$inspector/plugin.sha256")
[ -n "$sum" ] || {
    echo "plugin.sh: no checksum for $asset in inspector/plugin.sha256" >&2
    exit 1
}

out="$1/plugins/generic"
mkdir -p "$out"
curl -sSfL --retry 5 --retry-all-errors -o "$out/$file" \
    "https://github.com/status-im/status-qml-inspector/releases/download/$release/$asset"
if command -v sha256sum > /dev/null 2>&1; then
    actual=$(sha256sum "$out/$file" | cut -d' ' -f1)
else
    actual=$(shasum -a 256 "$out/$file" | cut -d' ' -f1)
fi
[ "$actual" = "$sum" ] || {
    echo "plugin.sh: wrong checksum of $asset: $actual" >&2
    exit 1
}
ls -l "$out/$file"
