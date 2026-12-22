"""Browser downloads open in the Android app that handles their file type."""

import os
from urllib.parse import urlsplit

import pytest

from pages.browser_page import BrowserPage
from support.multi_device_helpers import StepMixin
from support.platform import is_android

FIXTURE_BASE_URL = os.getenv("E2E_DOWNLOAD_FIXTURE_BASE_URL", "").rstrip("/")
# The apps that show the Download folder or the downloads list, where the
# folder fallback in StatusQtActivity.showDownload() lands.
FOLDER_APPS = {
    "com.google.android.documentsui",
    "com.android.documentsui",
    "com.sec.android.app.myfiles",
    "com.google.android.apps.nbu.files",
    "com.android.providers.downloads.ui",
}
# Android opens Settings > Install unknown apps first when Status may not install apps yet.
INSTALL_SETTINGS = "com.android.settings"


def is_install_flow(package: str) -> bool:
    # The installer package name differs between vendors; each ends in .packageinstaller.
    return package == INSTALL_SETTINGS or package.endswith(".packageinstaller")


@pytest.mark.skipif(
    not FIXTURE_BASE_URL,
    reason="Set E2E_DOWNLOAD_FIXTURE_BASE_URL to device-trusted HTTPS APK/PDF fixtures",
)
@pytest.mark.e2e
@pytest.mark.portrait
@pytest.mark.device_count(1)
class TestDownloadOpen(StepMixin):
    """Browser: tapping a completed download opens the file.

    One Android device with a fresh browser session. Files come from
    E2E_DOWNLOAD_FIXTURE_BASE_URL, an HTTPS host the device trusts.
    """

    @pytest.mark.spec("SC-BRW-13")
    @pytest.mark.parametrize("extension", ["apk", "pdf"])
    async def test_completed_download_opens_handler(self, extension):
        """Download a file, tap its download pill, and check which app opens.

        An APK opens the install flow. A PDF opens any app but a folder app:
        its viewer, or Android's "Open with" list. A folder app showing the
        Download folder fails both cases. Not caught: the folder fallback
        landing in the "Open with" list, or Status crashing on the tap.
        """
        if not is_android(self.driver):
            pytest.skip("Android download handlers only")
        parsed = urlsplit(FIXTURE_BASE_URL)
        assert parsed.scheme == "https" and parsed.netloc, (
            "E2E_DOWNLOAD_FIXTURE_BASE_URL must be HTTPS trusted by the device"
        )
        browser = BrowserPage(self.driver)

        async with self.step(self.device, "Open the browser"):
            browser.open_browser()
            status_package = browser.foreground_package()

        try:
            async with self.step(self.device, f"Download the {extension} fixture"):
                browser.load_url(f"{FIXTURE_BASE_URL}/status-fixture.{extension}")
                browser.wait_for_completed_download()

            async with self.step(self.device, f"Open the downloaded {extension}"):
                browser.open_completed_download()
                package = browser.wait_for_external_package(status_package)
                assert package not in FOLDER_APPS, (
                    f"Downloaded {extension} opened a folder app ({package}), not its handler"
                )
                # A PDF opens in its viewer, or in Android's "Open with" list when
                # several PDF apps are installed and none is the default.
                if extension == "apk":
                    assert is_install_flow(package), f"Expected the install flow, got {package!r}"
        finally:
            async with self.step(self.device, "Return to Status"):
                browser.return_from_external_app(status_package)
