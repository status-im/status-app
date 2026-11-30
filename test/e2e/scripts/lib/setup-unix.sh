#!/bin/bash
set -euo pipefail

here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
SETUP_ROOT=$(CDPATH= cd -- "$here/../.." && pwd)
# shellcheck source=setup-common.sh
. "$here/setup-common.sh"
# shellcheck source=ensure-dotenv.sh
. "$here/ensure-dotenv.sh"
cd "$SETUP_ROOT"

platform=${SETUP_PLATFORM:?}

case "$platform" in
    macos)
        [ "$(uname)" = Darwin ] || {
            echo "setup: this script is for macOS." >&2
            exit 1
        }
        arm_host || {
            echo "setup: this script is for Apple Silicon." >&2
            exit 1
        }
        ;;
    linux)
        [ "$(uname)" = Linux ] || {
            echo "setup: this script is for Linux." >&2
            exit 1
        }
        ;;
    *)
        echo "setup: unknown SETUP_PLATFORM=$platform" >&2
        exit 1
        ;;
esac

command -v git >/dev/null 2>&1 || {
    echo "setup: install git" >&2
    exit 1
}

# The plugin comes from its release. It is built from source for your own
# checkout of it (PLUGIN_SRC) and for an app that runs on your own Qt (QT_PREFIX).
get_plugin() { # <output directory> <build script>
    if [ -z "${PLUGIN_SRC:-}" ] && [ -z "${QT_PREFIX:-}" ]; then
        "$here/../inspector/download-plugin.sh" "$1"
        return
    fi
    echo "setup: building the plugin from source" >&2
    if [ "$platform" = macos ]; then
        xcode-select -p >/dev/null 2>&1 || {
            echo "setup: install Xcode Command Line Tools: xcode-select --install" >&2
            exit 1
        }
        command -v cmake >/dev/null 2>&1 || {
            echo "setup: install CMake: brew install cmake" >&2
            exit 1
        }
    else
        # The Linux build runs in a container.
        command -v docker >/dev/null 2>&1 || {
            echo "setup: install Docker" >&2
            exit 1
        }
        docker info >/dev/null 2>&1 || {
            echo "setup: start Docker" >&2
            exit 1
        }
    fi
    "$2" "$1"
}

py=$(ensure_python)
case "$platform" in
    macos)
        out=${SETUP_PLUGIN_OUT:-$HOME/.cache/status-e2e-qt/qmlinspector-macos}
        get_plugin "$out" "$here/../inspector/build-plugin-macos.sh"
        ;;
    linux)
        out=${SETUP_PLUGIN_OUT:-/tmp/qmlinspector}
        get_plugin "$out" "$here/../inspector/build-plugin.sh"
        ;;
esac

ensure_dotenv
plugins=${1:-$out/plugins}
create_venv "$py" "$plugins"
if [ -f .env ]; then set -a; # shellcheck disable=SC1091
. ./.env; set +a; fi
if [ "${E2E_SKIP_WAKU_FLEET:-}" = 1 ]; then
    echo "setup: E2E_SKIP_WAKU_FLEET=1, skipping local Waku fleet" >&2
elif ! SETUP_PYTHON="$SETUP_ROOT/.venv/bin/python" "$here/../start-waku-fleet.sh"; then
    echo "setup: no local Waku fleet; the tests with two instances need it" >&2
fi
echo "setup: activate with: source .venv/bin/activate"
echo "setup: INSPECTOR_PLUGINS=$plugins"