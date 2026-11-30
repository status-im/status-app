#!/bin/bash
# Downloads the inspector plugin for this machine from the release of
# status-qml-inspector that versions.env names. CI and the setup scripts use it;
# build-plugin*.sh builds the plugin from source instead.
# usage: download-plugin.sh <output directory>
# Result: <output directory>/plugins/generic/
set -euo pipefail

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
# A Windows checkout may give these files CRLF line endings.
value() { tr -d '\r' < "$here/versions.env" | sed -n "s/^$1=//p"; }
release=$(value PLUGIN_RELEASE)
qt_version=$(value QT_VERSION)
case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) asset="linux-x86_64.so" file=libqmlinspector.so ;;
    Darwin-arm64) asset="macos-arm64.dylib" file=libqmlinspector.dylib ;;
    MINGW*-x86_64 | MSYS*-x86_64 | CYGWIN*-x86_64) asset="windows-x86_64.dll" file=qmlinspector.dll ;;
    *)
        echo "download-plugin.sh: release $release has no plugin for $(uname -s) $(uname -m)" >&2
        exit 1
        ;;
esac
asset="qmlinspector-qt$qt_version-$asset"
# The plugin fits one Qt version: a release has a file for each version it was built for.
sum=$(tr -d '\r' < "$here/plugin.sha256" | awk -v name="$asset" '$2 == name { print $1 }')
[ -n "$sum" ] || {
    echo "download-plugin.sh: no checksum for $asset in plugin.sha256" >&2
    exit 1
}

out="$1/plugins/generic"
mkdir -p "$out"
curl -sSfL --retry 5 --retry-all-errors -o "$out/$file" \
    "https://github.com/status-im/status-qml-inspector/releases/download/$release/$asset"
# From stdin: given a Windows path, sha256sum escapes the name and puts a backslash before the sum.
if command -v sha256sum > /dev/null 2>&1; then
    actual=$(sha256sum < "$out/$file" | cut -d' ' -f1)
else
    actual=$(shasum -a 256 < "$out/$file" | cut -d' ' -f1)
fi
[ "$actual" = "$sum" ] || {
    echo "download-plugin.sh: wrong checksum of $asset: $actual" >&2
    exit 1
}
ls -l "$out/$file"
