# Tools for the Linux and Android stages of ci/Jenkinsfile.finalize.
{
  fetchurl,
  mkShellNoCC,
  apksigner,
  gnupg,
  jdk_headless,
  jq,
  zip,
}:
mkShellNoCC {
  packages = [
    apksigner
    gnupg
    jdk_headless # jarsigner
    jq
    zip
  ];

  APPIMAGE_TOOL = fetchurl {
    url = "https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage";
    hash = "sha256-pgxN1/SZgtbhRFjfqvZ8soFBDIDCrXxobZ06HqS6SMs=";
    executable = true;
  };
  # Without it appimagetool downloads the latest runtime and puts that into the release.
  APPIMAGE_RUNTIME = fetchurl {
    url = "https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64";
    hash = "sha256-L8qLRDySUQ8Ug6iD9gBhrQm0a5eLJjHIB82HOkfsJg0=";
  };
  # Build containers have no FUSE.
  APPIMAGE_EXTRACT_AND_RUN = 1;
}
