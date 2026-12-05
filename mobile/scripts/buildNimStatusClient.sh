#!/usr/bin/env bash
set -ef pipefail
set -o xtrace

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
STATUS_DESKTOP=${STATUS_DESKTOP:-"../vendors/status-desktop"}
ARCH=${ARCH:-"amd64"}
ANDROID_ABI=${ANDROID_ABI:-"arm64-v8a"}
LIB_DIR=${LIB_DIR}
LIB_SUFFIX=${LIB_SUFFIX:-""}
OS=${OS:-"android"}
DEBUG=${DEBUG:-0}
PROFILE=${PROFILE:-0}
FLAG_DAPPS_ENABLED=${FLAG_DAPPS_ENABLED:-0}
FLAG_CONNECTOR_ENABLED=${FLAG_CONNECTOR_ENABLED:-0}
FLAG_KEYCARD_ENABLED=${FLAG_KEYCARD_ENABLED:-0}
FLAG_SINGLE_STATUS_INSTANCE_ENABLED=${FLAG_SINGLE_STATUS_INSTANCE_ENABLED:-0}
FLAG_BROWSER_ENABLED=${FLAG_BROWSER_ENABLED:-0}
FLAG_BUY_ENABLED=${FLAG_BUY_ENABLED:-1}
FLAG_SWAP_ENABLED=${FLAG_SWAP_ENABLED:-1}
FLAG_BRIDGE_ENABLED=${FLAG_BRIDGE_ENABLED:-1}
FLAG_ZERO_ONBOARDING=${FLAG_ZERO_ONBOARDING:-0}
FLAG_RESUME_AFTER_RESTART_ENABLED=${FLAG_RESUME_AFTER_RESTART_ENABLED:-0}

BUNDLE_IDENTIFIER=${BUNDLE_IDENTIFIER:-"app.status.mobile"}
DESKTOP_VERSION=$(cd "$STATUS_DESKTOP" && ./scripts/version.sh)
STATUSGO_VERSION=$(cd "$STATUS_DESKTOP/vendor/status-go" && ./scripts/version.sh)

if [[ "$ARCH" == "x86_64" ]]; then
    CARCH="amd64"
else
    CARCH="$ARCH"
fi

if [[ "$OS" == "ios" ]]; then
    PLATFORM_SPECIFIC=(--app:staticlib -d:ios --os:ios -d:nimqmlUseWidgets=false
        "-d:qrscanCmakeFlags=-DCMAKE_OSX_SYSROOT=${SDK:?} -DCMAKE_OSX_DEPLOYMENT_TARGET=${IOS_TARGET:?} -DCMAKE_C_COMPILER=$(xcrun -f clang) -DCMAKE_CXX_COMPILER=$(xcrun -f clang++)")
else
    PLATFORM_SPECIFIC=(--app:lib --os:android -d:android -d:androidNDK -d:lto -d:nimqmlUseWidgets=false -d:chronicles_sinks=textlines[logcat],textlines[file,nocolors] \
        --passL="-L$LIB_DIR" --passL="-lstatus_stub" --passL="-lStatusQ$LIB_SUFFIX" --passL="-lqrcodegen" --passL="-lssl_3" --passL="-lcrypto_3" --passL="-lstatus-keycard-qt" -d:taskpool \
        --passL="-Wl,--pack-dyn-relocs=android+relr" --passL="-Wl,--use-android-relr-tags" \
        --passL="-Wl,--version-script=$SCRIPT_DIR/android/libnim.map" \
        "-d:qrscanCmakeFlags=-DCMAKE_TOOLCHAIN_FILE=${ANDROID_NDK_ROOT:?}/build/cmake/android.toolchain.cmake -DANDROID_PLATFORM=android-${ANDROID_API:?} -DANDROID_STL=c++_static")
fi

if [ -n "$USE_QML_SERVER" ]; then
  QML_SERVER_DEFINES="-d:USE_QML_SERVER=$USE_QML_SERVER"
else
  QML_SERVER_DEFINES=""
fi

echo "Building status-client for $ARCH using compiler: $CC"

cd "$STATUS_DESKTOP"

# setting compile time feature flags
FEATURE_FLAGS=(
    FLAG_DAPPS_ENABLED=$FLAG_DAPPS_ENABLED
    FLAG_CONNECTOR_ENABLED=$FLAG_CONNECTOR_ENABLED
    FLAG_KEYCARD_ENABLED=$FLAG_KEYCARD_ENABLED
    FLAG_SINGLE_STATUS_INSTANCE_ENABLED=$FLAG_SINGLE_STATUS_INSTANCE_ENABLED
    FLAG_BROWSER_ENABLED=$FLAG_BROWSER_ENABLED
    FLAG_BUY_ENABLED=$FLAG_BUY_ENABLED
    FLAG_SWAP_ENABLED=$FLAG_SWAP_ENABLED
    FLAG_BRIDGE_ENABLED=$FLAG_BRIDGE_ENABLED
    FLAG_ZERO_ONBOARDING=$FLAG_ZERO_ONBOARDING
    FLAG_RESUME_AFTER_RESTART_ENABLED=$FLAG_RESUME_AFTER_RESTART_ENABLED
)

# app configuration defines
APP_CONFIG_DEFINES=(
    --outdir:./bin
    -d:KDF_ITERATIONS=3200
    -d:DESKTOP_VERSION="$DESKTOP_VERSION"
    -d:STATUSGO_VERSION="$STATUSGO_VERSION"
    -d:GIT_COMMIT="$(git log --pretty=format:'%h' -n 1)"
    -d:PUSH_TOPIC="$BUNDLE_IDENTIFIER"
)

NIM_FLAGS=(
    --mm:orc
    -d:useMalloc
    # NOTE: -d:lto is intentionally NOT here. On the iOS --app:staticlib target,
    # LTO bitcode in the .a is mis-optimized at Xcode's final link, miscompiling
    # std/json %* JObject construction (CreateAccountRequest.toJson() -> empty {},
    # breaking account creation). LTO is re-added for Android below, where it works.
    --opt:size
    --cc:clang
    --cpu:"$CARCH"
    --noMain:on
    --clang.exe="$CC"
    --clang.linkerexe="$CC"
    --dynlibOverrideAll
    --nimcache:"$STATUS_DESKTOP"/nimcache
    # The app links Qt's Darwin camera-permission plugin itself (qmake on iOS).
    -d:qtcameraNoPermissionPlugin
)

if [ "$DEBUG" -eq 1 ]; then
    #TODO: filter nimqml logs and then set -d:debug instead of -d:release
    NIM_FLAGS+=(-d:release -d:nimTypeNames)
elif [ "$PROFILE" -eq 1 ]; then
    NIM_FLAGS+=(-d:release -d:nimTypeNames -d:qmldebug -d:qmlDebugPort:${QML_DEBUG_PORT:-49152} --passC:-DQT_QML_DEBUG)
else
    NIM_FLAGS+=(-d:release -d:production)
fi

# build status-client with feature flags
env "${FEATURE_FLAGS[@]}" "${NIM:?NIM must name the resolved Nim compiler (run make from the repo root)}" c --parallelBuild:"${NPROC:-0}" "${PLATFORM_SPECIFIC[@]}" "${APP_CONFIG_DEFINES[@]}" ${QML_SERVER_DEFINES}  \
    "${NIM_FLAGS[@]}" \
    "$STATUS_DESKTOP"/src/nim_status_client.nim

mkdir -p "$LIB_DIR"

cp "$STATUS_DESKTOP/bin/libnim_status_client$LIB_EXT" "$LIB_DIR/libnim_status_client$LIB_EXT"

# A static library carries no link flags: Status.pro links the ZXing that
# nim-qrscan built into nimcache for this compile. qrscan keys its build
# directory on the CMake flags, so builds with other flags (another IOS_TARGET)
# may sit next to it: pick the one whose cache has all of ours.
if [[ "$OS" == "ios" ]]; then
    zxing=
    for cache in $(find "$STATUS_DESKTOP/nimcache" -maxdepth 2 -path "*/zxing-ios-$CARCH-*/CMakeCache.txt"); do
        grep -q -x "CMAKE_OSX_SYSROOT:[A-Z]*=$SDK" "$cache" &&
        grep -q -x "CMAKE_OSX_DEPLOYMENT_TARGET:[A-Z]*=$IOS_TARGET" "$cache" &&
        grep -q -x "CMAKE_C_COMPILER:[A-Z]*=$(xcrun -f clang)" "$cache" &&
        grep -q -x "CMAKE_CXX_COMPILER:[A-Z]*=$(xcrun -f clang++)" "$cache" &&
        zxing="$(dirname "$cache")/core/libZXing.a" && break
    done
    [ -f "$zxing" ] || { echo "No ZXing build for $SDK/$CARCH/$IOS_TARGET in $STATUS_DESKTOP/nimcache" >&2; exit 1; }
    cmp -s "$zxing" "$LIB_DIR/libZXing.a" || cp "$zxing" "$LIB_DIR/libZXing.a"
fi
