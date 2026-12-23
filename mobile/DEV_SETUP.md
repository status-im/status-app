## Developer Setup Guide

This section is for developers who want full control over the build environment.

### iOS Development Setup

#### Prerequisites

- Python 3.x
- Qt 6.12.1
- Xcode 16 or newer (iOS 18 SDK)
- iPad Pro simulator

#### Setup Steps

1. **Install Qt for iOS (skip if you have it already):**
```bash
pip3 install -U pip
pip3 install "git+https://github.com/miurahr/aqtinstall@4c759852b1108cc801d8e24979136b895b5155d4"

# Install Qt 6.12.1. Qt 6.12 has one kit per target: ios_device for IPHONE_SDK=iphoneos,
# ios_simulator_x86_64 for IPHONE_SDK=iphonesimulator (the default; the simulator build is x86_64)
aqt install-qt mac ios 6.12.1 ios_device -O $HOME/qt -m all --autodesktop
aqt install-qt mac ios 6.12.1 ios_simulator_x86_64 -O $HOME/qt -m all

# If the above fails on arm64, prefix the commands with: arch -x86_64

# Simulator (IPHONE_SDK=iphonesimulator)
export QTDIR=$HOME/qt/6.12.1/ios_simulator_x86_64
# Device (IPHONE_SDK=iphoneos)
# export QTDIR=$HOME/qt/6.12.1/ios_device
export PATH=$QTDIR/bin:$HOME/qt/6.12.1/macos/libexec:$HOME/qt/6.12.1/macos/bin:${PATH}
```

2. **Build and run:**
```bash
make mobile-run
```

Running the app requires a code sign identity. See [Signing](#signing)

#### Keycard

The keycard support is disabled by default in the mobile makefile for IOS. It requires a paid apple developer account to run the app with NFC enabled.

To enable keycard use the `USE_STATUS_KEYCARD_QT=1` flag for the main Makefile and use a paid account by updating the `QMAKE_DEVELOPMENT_TEAM` flag and the bundle if (if the development team isn't Status).

#### Signing

Automatic code signing is enabled by default using the Status org team (`8B5X2M6H2Y`).
Signing is required for deploying to physical iOS devices. You need to be added to the Team in Apple Developer Portal.
Please ask Infra team if you're not already added. You would also need to open Xcode (only once) and make sure you have logged 
in with the same apple ID that's part of the development team set up in Apple Developer Portal.

#### Share extension

The iOS build embeds a share extension (`StatusShareExtension.appex`) that makes Status appear in the iOS share sheet. Sources live in `mobile/ios/shareExtension/` (own Xcode project, Info.plist and entitlements — the app itself is qmake-generated, so there is no shared Xcode project to add the target to).

Build flow (automatic, part of `make mobile-build` / `make mobile-run` for iOS):

1. `mobile/scripts/buildApp.sh` builds the app as before.
2. As a post-link step it calls `mobile/scripts/ios/buildShareExtension.sh`, which builds the extension via `xcodebuild` (same SDK/arch/signing mode as the app; the extension bundle id is `<host bundle id>.ShareExtension`), copies the `.appex` into the app bundle's `PlugIns/`, and re-signs the outer app (embedding invalidates the app's signature seal). In fastlane CI mode signing is disabled for both app and extension; fastlane signs afterwards.

Set `FLAG_SHARE_EXTENSION_ENABLED=0` to skip the extension build entirely.

Hand-off mechanics (fork issue #13): the extension writes a payload into the shared App Group container `group.app.status.mobile` (the *pending intake slot*, file `pending-intake/share.json`) and wakes the host app via the unsupported responder-chain `openURL` workaround (`<host bundle id>://share-intake`, e.g. `app.status.mobile://share-intake` — the wake scheme is the host's bundle id so co-installed variants can't hijack each other's wake; the shared `status-app` scheme is claimed only by the release variant, fork issue #48). The host app reads, logs and clears the slot when the wake URL arrives — or, if the wake fails, on the next manual app open (degraded fallback, no data loss). The App Group is declared in both `Status.entitlements` and `Status-NoKeycard.entitlements`; iOS App Groups work with free personal teams too.

To verify: build and run on a simulator or device, share some text from Notes/Safari, pick Status in the share sheet, and look for `share intake delivered from pending intake slot` in the app log. To test the fallback, remove the wake step (or kill the app before it foregrounds) and open Status manually — the payload must still be logged.



### Android Development Setup

#### Prerequisites - can be installed using the Android Studio
- JDK 21
  - Settings > Build, Execution, Deployment > Build Tools > Gradle: Gradle JDK - Download JDK - Select 21 
- Android SDK
  - Settings > Languages & Framework > Android SDK - Select Android 17 - Apply
- Android NDK 30.0.16248370
  - Settings > Languages & Framework > Android SDK > SDK Tools tab - Check Show Package Details - NDK (Side by side) > Select 30.0.16248370 - Apply
- Platform android-37.0
	- Installed with Android 17
- Android emulator (optional)
  - Installed with Android Studio
- Android command-line tools
  - Settings > Languages & Framework > Android SDK > SDK Tools tab - Select Android SDK Command-line Tools - Apply

#### Setup Steps

1. **Install Qt for Android (skip if you have it already):**


Note: It's best to install the qt architecture matching the system architecture

```bash
# For Qt6 (includes desktop tools)
# arm host
aqt install-qt mac android 6.12.1 android_arm64_v8a -O $HOME/qt -m all --autodesktop
# x64 host
aqt install-qt mac android 6.12.1 android_x86_64 -O $HOME/qt -m all --autodesktop
# optional
aqt install-qt mac android 6.12.1 android_x86 -O $HOME/qt -m all
aqt install-qt mac android 6.12.1 android_armv7 -O $HOME/qt -m all
```
2. **Set environment variables:**
```bash
# Set Java home
export JAVA_HOME=/path/to/jdk

# Set Android SDK and NDK paths
export ANDROID_SDK_ROOT=/path/to/android-sdk
export ANDROID_NDK_ROOT=/path/to/android-ndk/30.0.16248370

# Add Android tools to PATH
export PATH="$ANDROID_SDK_ROOT/emulator:$ANDROID_SDK_ROOT/tools:$ANDROID_SDK_ROOT/tools/bin:$ANDROID_SDK_ROOT/platform-tools:$PATH"

# Add Qt to PATH. Qt6 needs both android bin and host libexec and host bin (in this order!)
export QTDIR='/your/Qt/Preferred/Folder' # CHANGE ME
export QTTARGET='yourQtHostTarget' # CHANGE ME
export PATH="$QTDIR/6.12.1/$QTTARGET/bin:$QTDIR/6.12.1/$QTTARGET/libexec:$QTDIR/6.12.1/$QTTARGET/bin:${PATH}"

```

3. **Validate the environment**
```
qmake --version # prints qmake for android
java --version # 21.x
emulator --version # execution works
echo $ANDROID_NDK_ROOT # points to 30.0.16248370
ls -l $ANDROID_SDK_ROOT/platforms/android-37.0 # android-37.0 is installed
avdmanager --version
sdkmanager --version
adb --version
```

4. **Build and run:**
```bash
make mobile-run
```

## Build System Documentation

### Environment Variables

The build system uses several environment variables to control the build process:

#### Build Control Variables
- `NIMBLE`: nimble 0.26.2 or newer (defaults to `nimble` on `PATH`). The Nim compiler comes from `nim_status_client.nimble`

#### Platform Configuration
- `OS`: Target platform (`ios` or `android`)
	- qmake driven
- `ARCH`: Target architecture
	- defaults to host arch for android and `x86_64` for ios simulator
	- iOS: `arm64` (device) or `x86_64` (simulator)
	- Android: `arm64` (arm64-v8a), `arm` (armeabi-v7a), `x86_64`, or `x86`
- `PATH`: Should contain the path to Android or iOS Qt installation `bin` folder

#### Android-specific Variables
- `ANDROID_API`: Android API level (default: 28)
- `ANDROID_NDK_ROOT`: Path to Android NDK
- `ANDROID_SDK_ROOT`: Path to Android SDK
- `JAVA_HOME`: Path to JDK installation

#### iOS-specific Variables
- `IPHONE_SDK`: iOS SDK to use (`iphoneos` or `iphonesimulator`)
- `IOS_TARGET`: Minimum iOS version (18 for Qt 6.12)
- `FLAG_SHARE_EXTENSION_ENABLED`: Build + embed the share extension (default: 1; set 0 to skip)

### Qt Version Compatibility

#### Qt6
- iOS minimum deployment target: iOS 18
- iOS simulator: iPad Pro
- Android compile SDK: API 37 (Android 17)
- Android target SDK: API 36
- Android NDK: 30.0.16248370
- Android API: 28
- JDK: 21

### Directory Structure
- `mobile/bin`: Final build outputs
- `mobile/lib`: Compiled libraries
- `mobile/build`: Intermediate build files
- `mobile/scripts`: Build scripts and utilities

### Key Components
- Status Go
- StatusQ
- OpenSSL
- QRCodeGen
- Nim Status Client

### Build Targets
- `make mobile-build`: Build all components
- `make mobile-clean`: Clean all build artifacts
- `make mobile-run`: Build and run the application
