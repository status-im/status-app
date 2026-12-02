#!/usr/bin/env bash
set -eo pipefail

CWD=$(realpath "$(dirname "$0")")
REPO_ROOT=$(realpath "$CWD/../..")

ARCH=${ARCH:-amd64}
SDK=${SDK:-iphonesimulator}
BUILD_DIR=${BUILD_DIR:-"$CWD/../build"}
GRADLE_TARGETS=${GRADLE_TARGETS:-"assembleRelease"}
BUILD_VARIANT=${BUILD_VARIANT:-"release"}
FLAG_KEYCARD_ENABLED=${FLAG_KEYCARD_ENABLED:-1}

QMAKE_BIN="${QMAKE:-qmake}"
QMAKE_CONFIG=("CONFIG+=device" "CONFIG+=release" ${QMAKE_EXTRA_CONFIG:+CONFIG+=$QMAKE_EXTRA_CONFIG})

# Derive names from variant: pr -> StatusPR, release -> Status
OUTPUT_NAME="Status"
[[ "$BUILD_VARIANT" == "pr" ]] && OUTPUT_NAME="StatusPR"

echo "Building $OUTPUT_NAME for ${OS}, variant: ${BUILD_VARIANT}"

mkdir -p "${BUILD_DIR}"
cd "${BUILD_DIR}"

STATUS_DESKTOP=${STATUS_DESKTOP:-"../vendors/status-desktop"}
VERSION=$(cd "$STATUS_DESKTOP" && git describe --tags --always | cut -d- -f1 | cut -d. -f1-3 | sed 's/^v//')
BUILD_VERSION="${CHANGE_ID:+${CHANGE_ID}.}$(($(date +%s) / 60))"

echo "Version: $VERSION, build: $BUILD_VERSION"

# Configure qmake with keycard flag
QMAKE_DEFINES=()
if [[ "${FLAG_KEYCARD_ENABLED}" == "1" ]]; then
  QMAKE_DEFINES=("DEFINES+=FLAG_KEYCARD_ENABLED")
fi

if [[ "${OS}" == "android" ]]; then
  [[ -z "${JAVA_HOME}" ]] && { echo "JAVA_HOME is not set"; exit 1; }

  STATUSQ_DIR=${STATUSQ:-"${STATUS_DESKTOP}/ui/StatusQ"}
  MOBILEWEBVIEW_JAVA_DIR_FILE="${STATUSQ_DIR}/build/${OS}/StatusQ/mobilewebview_java_dir.txt"
  if [[ -z "${MOBILEWEBVIEW_ANDROID_JAVA_SRC}" && -f "${MOBILEWEBVIEW_JAVA_DIR_FILE}" ]]; then
    MOBILEWEBVIEW_ANDROID_JAVA_SRC="$(<"${MOBILEWEBVIEW_JAVA_DIR_FILE}")"
  fi

  # Export BUILD_VARIANT and BUNDLE_IDENTIFIER for build.gradle to pick up
  export BUILD_VARIANT
  export BUNDLE_IDENTIFIER

  # Drop .note.gnu.build-id and keep absolute paths out of the built objects.
  QMAKE_REPRO_ARGS=(
    "QMAKE_LFLAGS+=-Wl,--build-id=none"
    "QMAKE_CFLAGS+=-ffile-prefix-map=${BUILD_DIR}=."
    "QMAKE_CFLAGS+=-ffile-prefix-map=${REPO_ROOT}=."
    "QMAKE_CFLAGS+=-ffile-prefix-map=${HOME}=."
    "QMAKE_CXXFLAGS+=-ffile-prefix-map=${BUILD_DIR}=."
    "QMAKE_CXXFLAGS+=-ffile-prefix-map=${REPO_ROOT}=."
    "QMAKE_CXXFLAGS+=-ffile-prefix-map=${HOME}=."
  )
  "$QMAKE_BIN" "$CWD/../wrapperApp/Status.pro" "${QMAKE_CONFIG[@]}" -spec android-clang \
    ANDROID_ABIS="${ANDROID_ABI:-arm64-v8a}" VERSION="$VERSION" "${QMAKE_DEFINES[@]}" \
    -after "${QMAKE_REPRO_ARGS[@]}"

  make -j"$(nproc)" apk_install_target

  androiddeployqt \
    --input "$BUILD_DIR/android-${OUTPUT_NAME}-deployment-settings.json" \
    --output "$BUILD_DIR/android-build" \
    --android-platform android-37.0 \
    --verbose --aux-mode

  # Package service-only libs into the APK without adding them to Qt's
  # bundled_libs auto-load list. Qt has no qmake variable for "package only",
  # so we drop the libs into android-build/libs/<abi>/ directly after
  # androiddeployqt (gradle's jniLibs.srcDirs=['libs'] picks them up).
  # These are loaded by the :statusgo service via System.loadLibrary("status_service")
  # and must NOT be dlopen'd in the UI process (see mobile/wrapperApp/Status.pro).
  # cp -f overwrites any stale copy androiddeployqt may have left from a prior
  # build when these libs were still in ANDROID_EXTRA_LIBS.
  for lib in libstatus.so libstatus_service.so libsds.so; do
    cp -f "$CWD/../lib/android/qt${QT_MAJOR}/$lib" "$BUILD_DIR/android-build/libs/arm64-v8a/$lib"
  done

  # android-build/ is shared between variants; drop the other variant's main lib
  for stale in Status StatusPR; do
    [[ "$stale" == "$OUTPUT_NAME" ]] || rm -f "$BUILD_DIR/android-build/libs/arm64-v8a/lib${stale}_arm64-v8a.so"
  done

  # Qt System.load()s every deployed Qt lib at startup; drop the unused ones and keep
  # only the DT_NEEDED/JNI_OnLoad libs in its eager lists
  python3 -I "$CWD/android/trim_qt_deploy.py" "$BUILD_DIR/android-build" \
    "$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/$(uname -s | tr '[:upper:]' '[:lower:]')-x86_64/bin/llvm-readelf" \
    "${ANDROID_ABI:-arm64-v8a}" "$CWD/android/qt-deploy-deny.txt" "$OUTPUT_NAME"

  "$CWD/android/checkPageAlignment.sh" "$BUILD_DIR/android-build/libs/arm64-v8a"

  # Copy custom Android files, preserve Qt-generated libs.xml
  cp "$CWD/../android/qt${QT_MAJOR}"/{AndroidManifest.xml,build.gradle,settings.gradle,gradle.properties,proguard-rules.pro} "$BUILD_DIR/android-build/"
  rsync -a --exclude='libs.xml' "$CWD/../android/qt${QT_MAJOR}/res/" "$BUILD_DIR/android-build/res/" 2>/dev/null || true
  rsync -a "$CWD/../android/qt${QT_MAJOR}/src/" "$BUILD_DIR/android-build/src/" 2>/dev/null || true
  rsync -a "$CWD/../android/qt${QT_MAJOR}/aidl/" "$BUILD_DIR/android-build/aidl/" 2>/dev/null || true

  if [[ -n "${MOBILEWEBVIEW_ANDROID_JAVA_SRC}" && \
        -f "${MOBILEWEBVIEW_ANDROID_JAVA_SRC}/org/mobilewebview/MobileWebView.java" ]]; then
    echo "Including MobileWebView Java sources from: ${MOBILEWEBVIEW_ANDROID_JAVA_SRC}"
    rsync -a "${MOBILEWEBVIEW_ANDROID_JAVA_SRC}/org/" "$BUILD_DIR/android-build/src/org/"
  fi

  cd "$BUILD_DIR/android-build"

  BIN_DIR=${BIN_DIR:-"$CWD/../bin/android/qt6"}
  mkdir -p "$BIN_DIR"

  # Determine build type from GRADLE_TARGETS
  if [[ "$GRADLE_TARGETS" == *"Profile"* ]]; then
    BUILD_TYPE="profile"
  elif [[ "$GRADLE_TARGETS" == *"Debug"* ]]; then
    BUILD_TYPE="debug"
  elif [[ "$GRADLE_TARGETS" == *"Fdroid"* ]]; then
    BUILD_TYPE="fdroid"
  else
    BUILD_TYPE="release"
  fi

  # Gradle output paths (may be signed or unsigned depending on environment)
  APK_DIR="build/outputs/apk/${BUILD_TYPE}"
  export APK_OUT="${APK_DIR}/android-build-${BUILD_TYPE}.apk"
  export APK_OUT_UNSIGNED="${APK_DIR}/android-build-${BUILD_TYPE}-unsigned.apk"
  AAB_OUT="build/outputs/bundle/${BUILD_TYPE}/android-build-${BUILD_TYPE}.aab"

  # Build with specified gradle targets
  # shellcheck disable=SC2086 # intentional word splitting for multiple gradle tasks
  $("$QMAKE_BIN" -query QT_INSTALL_PREFIX)/src/3rdparty/gradle/gradlew ${GRADLE_TARGETS} --no-daemon --console=plain

  echo "APK outputs:"
  find build/outputs/apk -name '*.apk' 2>/dev/null || echo "No APKs found"

  # Copy whichever artifacts were built
  BUILT=""
  if [[ -f "$APK_OUT" ]]; then
    cp "$APK_OUT" "$BIN_DIR/${OUTPUT_NAME}.apk"
    BUILT="$BIN_DIR/${OUTPUT_NAME}.apk"
  elif [[ -f "$APK_OUT_UNSIGNED" ]]; then
    cp "$APK_OUT_UNSIGNED" "$BIN_DIR/${OUTPUT_NAME}.apk"
    BUILT="$BIN_DIR/${OUTPUT_NAME}.apk"
  fi
  if [[ -f "$AAB_OUT" ]]; then
    cp "$AAB_OUT" "$BIN_DIR/${OUTPUT_NAME}.aab"
    BUILT="$BUILT $BIN_DIR/${OUTPUT_NAME}.aab"
  fi
  # R8 mapping for retracing obfuscated stack traces; archive it with the APK.
  MAPPING_OUT="build/outputs/mapping/${BUILD_TYPE}/mapping.txt"
  if [[ -f "$MAPPING_OUT" ]]; then
    cp "$MAPPING_OUT" "$BIN_DIR/${OUTPUT_NAME}-mapping.txt"
  fi

  [[ -z "$BUILT" ]] && { echo "Error: No artifacts produced"; exit 1; }
  echo "Build succeeded:$BUILT"

else
  # Generate Info.plist from the template. Marker blocks are XML comments in
  # the template; deleting only the marker lines uncomments a block, deleting
  # the whole range drops it. Markers may be indented; match by substring
  # (not anchors).
  echo "Generating Info.plist (FLAG_KEYCARD_ENABLED=${FLAG_KEYCARD_ENABLED}, BUILD_VARIANT=${BUILD_VARIANT})..."
  PLIST_SED=()
  if [[ "${FLAG_KEYCARD_ENABLED}" == "1" ]]; then
    # Enable NFC/Keycard support
    PLIST_SED+=(-e '/KEYCARD_NFC_START/d' -e '/KEYCARD_NFC_END/d')
  else
    # Disable NFC/Keycard support
    PLIST_SED+=(-e '/KEYCARD_NFC_START/,/KEYCARD_NFC_END/d')
  fi
  if [[ "${BUILD_VARIANT}" == "release" ]]; then
    # Only the release variant claims the public status-app:// scheme; a
    # co-installed PR/debug build must not steal public deep links. The
    # variant-unique PRODUCT_BUNDLE_IDENTIFIER wake scheme is unconditional
    # in the template (issue #48).
    PLIST_SED+=(-e '/RELEASE_URL_SCHEME_START/d' -e '/RELEASE_URL_SCHEME_END/d')
  else
    PLIST_SED+=(-e '/RELEASE_URL_SCHEME_START/,/RELEASE_URL_SCHEME_END/d')
  fi
  sed "${PLIST_SED[@]}" "$CWD/../ios/Info.plist.template" > "$BUILD_DIR/Info.plist"

  XCODE_FLAGS=(-configuration Release -sdk "$SDK" -arch "$ARCH" CURRENT_PROJECT_VERSION="$BUILD_VERSION")
  if [[ "${QMAKE_EXTRA_CONFIG:-}" == "fastlane" ]]; then
    # CI: disable signing; fastlane handles it after the build.
    XCODE_FLAGS+=(CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO)
  else
    # Local: allow xcodebuild to auto-download provisioning profiles.
    XCODE_FLAGS+=(-allowProvisioningUpdates)
  fi

  # qmake's ccache feature does nothing in an Xcode project, so a compiler launcher
  # such as ccache wraps the compilers here. The linkers stay as they are.
  if [[ -n "${CMAKE_CXX_COMPILER_LAUNCHER:-}" ]]; then
    for tool in clang clang++; do
      printf '#!/bin/sh\nexec %s "%s" "$@"\n' "$CMAKE_CXX_COMPILER_LAUNCHER" "$(xcrun -f "$tool")" > "$BUILD_DIR/$tool-launcher"
      chmod +x "$BUILD_DIR/$tool-launcher"
    done
    XCODE_FLAGS+=(CC="$BUILD_DIR/clang-launcher" CXX="$BUILD_DIR/clang++-launcher"
      LD="$(xcrun -f clang)" LDPLUSPLUS="$(xcrun -f clang++)" COMPILER_INDEX_STORE_ENABLE=NO)
  fi

  BIN_DIR=${BIN_DIR:-"$CWD/../bin/ios"}
  mkdir -p "$BIN_DIR"

  "$QMAKE_BIN" "$CWD/../wrapperApp/Status.pro" "${QMAKE_CONFIG[@]}" -spec macx-ios-clang CONFIG+="$SDK" VERSION="$VERSION" "${QMAKE_DEFINES[@]}" -after

  # Remove stale symlink from previous install that prevents xcodebuild mkdir
  rm -f "${BUILD_DIR}/Release-${SDK}/${OUTPUT_NAME}.app"

  xcodebuild "${XCODE_FLAGS[@]}" -target "Qt Preprocess" | xcbeautify
  xcodebuild "${XCODE_FLAGS[@]}" -target "$OUTPUT_NAME" install DSTROOT="$BIN_DIR" INSTALL_PATH="/" TARGET_BUILD_DIR="$BIN_DIR" | xcbeautify

  [[ ! -e "$BIN_DIR/${OUTPUT_NAME}.app/Info.plist" ]] && { echo "Build failed"; exit 1; }

  # Audit the installed executable, after libstatus's static archive is linked.
  TKL_TARGET_OS=ios bash "$REPO_ROOT/vendor/status-go/scripts/check_tkl_exports.sh" \
    "$BIN_DIR/${OUTPUT_NAME}.app/$OUTPUT_NAME"

  # Post-link: build + embed the share extension into PlugIns/ and re-sign
  # (see mobile/ios/shareExtension/ and mobile/scripts/ios/buildShareExtension.sh).
  if [[ "${FLAG_SHARE_EXTENSION_ENABLED:-1}" == "1" ]]; then
    SDK="$SDK" ARCH="$ARCH" BUILD_DIR="$BUILD_DIR" \
    VERSION="$VERSION" BUILD_VERSION="$BUILD_VERSION" \
    QMAKE_EXTRA_CONFIG="${QMAKE_EXTRA_CONFIG:-}" \
      "$CWD/ios/buildShareExtension.sh" "$BIN_DIR/${OUTPUT_NAME}.app"
  else
    echo "Skipping share extension (FLAG_SHARE_EXTENSION_ENABLED=0)"
  fi

  echo "Build succeeded: $BIN_DIR/${OUTPUT_NAME}.app"
fi
