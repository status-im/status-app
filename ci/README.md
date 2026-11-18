# Description

GitHub Actions builds and tests the app (`.github/workflows`). The `Jenkinsfile`s here sign the releases and build the F-Droid and Flatpak packages.

## Packaging in two steps

The machine that compiles the app has neither the signing keys nor the API keys and proxy credentials. GitHub Actions compiles; a Jenkins job on our own hosts adds the credentials and signs.

### 1. Build, on GitHub Actions

Each platform has a workflow of its own, `.github/workflows/ci-{linux,macos,windows,android,ios}.yml`. It compiles the app without credentials and packages it with the three API keys stored in GitHub and no real signature, for trying it out.

A `release/*` branch or a tag builds the release variant, anything else the pull request variant. The release variant also uploads what the signing job needs. The artifacts are named `Status-<ref>-<commit>-` followed by:

| Platform | Artifact | Content |
| --- | --- | --- |
| Linux | `linux-x86_64-bundle.tar.gz` | the AppDir, from `make bundle-linux` |
| macOS | `macos-aarch64-bundle.tar.gz` | `Status.app`, from `make bundle-macos` |
| Windows | `windows-x86_64-bundle.tar.gz` | the folder the installer packs, from `make bundle-windows` |
| Android | `android-arm64-bundle.apk` | the APK, signed with the pull request key |
| Android | `android-arm64-bundle.aab` | the bundle for the Play Store |
| iOS | `ios-arm64-unsigned.ipa` | the app in the layout of an `.ipa` |

Each file gets an [attestation](https://docs.github.com/en/actions/security-for-github-actions/using-artifact-attestations): a signed statement of which workflow built it and from which ref.

### 2. Sign, on Jenkins

[`Jenkinsfile.finalize`](./Jenkinsfile.finalize) takes a `PLATFORM` and the `RUN_ID` of a run of that platform's workflow, so each platform is signed, and signed again, on its own. It:

1. downloads the artifact and verifies its attestation ([`fetch-bundle.sh`](./fetch-bundle.sh)): it must come from a `release/*` branch or a tag;
2. writes the build config file into the app from the `STATUS_BUILD_*` credentials;
3. signs and packages: `scripts/finalize-{linux,macos,windows}.sh`, `mobile/scripts/android/finalize.sh`, or the fastlane lane for iOS;
4. notarizes the macOS package, then uploads and archives every package with its SHA-256;
5. with `PUBLISH`, adds the package to the draft of the GitHub release of its tag ([`publish-release.sh`](./publish-release.sh)). Publishing the draft is left to a person;
6. sends the iOS package to TestFlight.

The job is `status-app/release/finalize` in [infra-jenkins-casc](https://github.com/status-im/infra-jenkins-casc). Its path must contain `/release/`: `status-jenkins-lib` picks the release credentials by it.

Nothing is compiled, and the scripts need neither Qt nor the git submodules. The Linux and Android stages run in a small container and take their tools from `nix develop .#sign` ([`nix/signshell.nix`](../nix/signshell.nix)). `make pkg-linux`, `make pkg-macos` and `make pkg-windows` still run both steps on one machine.

### The build config file

[`scripts/write-build-config.sh`](../scripts/write-build-config.sh) writes `build-config.json` from the `STATUS_BUILD_*` environment variables: `STATUS_BUILD_INFURA_TOKEN=abc` becomes `"INFURA_TOKEN": "abc"`. It goes into the package before signing, so the signature covers it. The app reads it at startup ([`src/build_config.nim`](../src/build_config.nim)); an option takes the first value found in:

1. the command line
2. the `STATUS_RUNTIME_*` environment variable
3. the build config file
4. the value compiled in from the `STATUS_BUILD_*` environment variable

A file that cannot be parsed stops the app at startup. Keys the app does not know are ignored.

## iOS

iOS builds use **fastlane** with **match** for code signing management.

For detailed documentation on iOS signing, fastlane configuration, and certificate management, see [`mobile/fastlane/README.md`](../mobile/fastlane/README.md).

