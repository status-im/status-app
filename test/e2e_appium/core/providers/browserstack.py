from __future__ import annotations

import logging
import os
from datetime import datetime, timezone
from typing import Dict, Optional

from appium import webdriver
from appium.options.common import AppiumOptions
from appium.webdriver.appium_connection import AppiumConnection
from selenium.webdriver.remote.client_config import ClientConfig
import requests

from .base import Provider, SessionMetadata
from ..environment import ConfigurationError, DeviceConfig
from .browserstack_plan import BrowserStackPlanClient, BrowserStackPlanStatus


logger = logging.getLogger(__name__)


class BrowserStackProvider(Provider):
    """Provider implementation using BrowserStack App Automate."""

    HUB_URL = "https://hub-cloud.browserstack.com/wd/hub"

    def __init__(self, env_config):
        super().__init__(env_config)
        auth_cfg = env_config.get_provider_option("auth", {})
        self.username = env_config.resolve_template(auth_cfg.get("username", ""))
        self.access_key = env_config.resolve_template(auth_cfg.get("access_key", ""))
        if not self.username or not self.access_key:
            raise ConfigurationError(
                "BrowserStack credentials are required. Set BROWSERSTACK_USERNAME "
                "and BROWSERSTACK_ACCESS_KEY."
            )
        self.hub_url = env_config.get_provider_option("hub_url", self.HUB_URL)
        project_name_option = env_config.get_provider_option(
            "project_name", "Status E2E Appium"
        )
        if isinstance(project_name_option, str):
            self.project_name = env_config.resolve_template(project_name_option)
        else:
            self.project_name = project_name_option
        self.sdk_options = env_config.get_provider_option("sdk", {})
        plan_cache_ttl = int(env_config.get_provider_option("plan_cache_ttl", 10))
        self._plan_client: Optional[BrowserStackPlanClient] = BrowserStackPlanClient(
            self.username,
            self.access_key,
            cache_ttl=plan_cache_ttl,
        )

    def create_driver(
        self,
        device: DeviceConfig,
        metadata: Optional[SessionMetadata] = None,
    ) -> webdriver.Remote:
        metadata = metadata or SessionMetadata()
        capabilities = self.build_capabilities(device, metadata)

        app_cfg = self.env_config.get_provider_option("app", {})
        app_id = self.env_config.resolve_template(app_cfg.get("app_id_template", ""))
        if app_id:
            capabilities["app"] = app_id

        # Strip Android-only capabilities when targeting iOS
        platform = (capabilities.get("platformName") or "").lower()
        if platform == "ios":
            self._strip_android_capabilities(capabilities)

        bstack_options = capabilities.setdefault("bstack:options", {})
        self._populate_metadata(bstack_options, metadata, device)

        options = AppiumOptions()
        options.load_capabilities(capabilities)

        client_config = ClientConfig(
            remote_server_addr=self.hub_url,
            username=self.username,
            password=self.access_key,
        )

        driver = webdriver.Remote(
            command_executor=AppiumConnection(client_config=client_config),
            options=options,
        )

        session_name = bstack_options.get("sessionName")
        if session_name:
            self._send_executor_command(
                driver,
                {
                    "action": "setSessionName",
                    "arguments": {"name": session_name},
                },
            )

        return driver

    def report_session_status(
        self,
        driver: webdriver.Remote,
        status: str,
        reason: Optional[str] = None,
    ) -> None:
        arguments: Dict[str, str] = {"status": status}
        if reason:
            arguments["reason"] = reason
        self._send_executor_command(
            driver,
            {"action": "setSessionStatus", "arguments": arguments},
        )

    def get_plan_status(
        self,
        *,
        force_refresh: bool = False,
    ) -> Optional[BrowserStackPlanStatus]:
        if not self._plan_client:
            return None
        return self._plan_client.get_plan_status(force_refresh=force_refresh)

    def report_session_status_via_api(
        self,
        session_id: Optional[str],
        status: str,
        reason: Optional[str] = None,
    ) -> None:
        """Report BrowserStack session status via REST API.

        This is useful when the WebDriver session has already been closed and
        browserstack_executor can no longer be used.
        """

        if not session_id:
            return

        url = (
            "https://api-cloud.browserstack.com/app-automate/sessions/"
            f"{session_id}.json"
        )
        payload: Dict[str, str] = {"status": status}
        if reason:
            payload["reason"] = reason

        try:
            response = requests.put(
                url,
                json=payload,
                auth=(self.username, self.access_key),
                headers={"Content-Type": "application/json"},
                timeout=10,
            )
            response.raise_for_status()
        except requests.RequestException as exc:  # pragma: no cover - network call
            logger.debug(
                "Failed to update BrowserStack session %s via REST API: %s",
                session_id,
                exc,
            )

    def _populate_metadata(
        self,
        bstack_options: Dict[str, str],
        metadata: SessionMetadata,
        device: DeviceConfig,
    ) -> None:
        timestamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
        overrides = {"TIMESTAMP": timestamp}
        if metadata.test_name:
            overrides["TEST_NAME"] = metadata.test_name
        if metadata.build_name:
            overrides["BUILD_NAME"] = metadata.build_name

        build_template = self.env_config.get_provider_option(
            "build_name_template", "Status E2E - ${TIMESTAMP}"
        )
        session_template = self.env_config.get_provider_option(
            "session_name_template", "${TEST_NAME:-Status Test}"
        )
        identifier_template = self.env_config.get_provider_option(
            "build_identifier_template", "${BUILD_IDENTIFIER:-${TIMESTAMP}}"
        )

        build_name = self._resolve_with_overrides(build_template, overrides)
        overrides.setdefault("BUILD_IDENTIFIER", timestamp)
        build_identifier = self._resolve_with_overrides(identifier_template, overrides)
        session_name = self._resolve_with_overrides(session_template, overrides)

        bstack_options.setdefault(
            "projectName", metadata.project_name or self.project_name
        )
        bstack_options.setdefault("buildName", build_name)
        if build_identifier:
            bstack_options.setdefault("buildIdentifier", build_identifier)
        bstack_options.setdefault("sessionName", session_name)
        if metadata.tags:
            bstack_options.setdefault("appium:options", {})
            if isinstance(bstack_options["appium:options"], dict):
                bstack_options["appium:options"].setdefault("tags", metadata.tags)

        per_session_options = self.sdk_options.get("reporting", {})
        for key, value in per_session_options.items():
            bstack_options.setdefault(key, value)

        # Ensure device context is always present in options for reporting
        defaults = self.env_config.device_defaults.get("capabilities", {})
        merged_caps = device.merged_capabilities(defaults)
        bstack_options.setdefault("osVersion", merged_caps.get("platformVersion"))
        bstack_options.setdefault("deviceName", merged_caps.get("deviceName"))

    # Capabilities that are valid only for Android / UiAutomator2 sessions.
    _ANDROID_ONLY_CAPS = frozenset({
        "appium:unicodeKeyboard",
        "appium:resetKeyboard",
        "appium:systemPort",
        "appPackage",
        "appActivity",
        "appium:appPackage",
        "appium:appActivity",
        "appium:optionalIntentArguments",
        # Legacy short-form keys that may leak from device_defaults
        "unicodeKeyboard",
        "resetKeyboard",
    })

    def _strip_android_capabilities(self, capabilities: Dict[str, str]) -> None:
        """Remove capabilities that are invalid for iOS / XCUITest sessions."""
        for key in list(capabilities):
            if key in self._ANDROID_ONLY_CAPS:
                logger.debug("Stripped Android-only capability for iOS session: %s", key)
                del capabilities[key]

    def _resolve_with_overrides(self, template: str, overrides: Dict[str, str]) -> str:
        original: Dict[str, Optional[str]] = {}
        try:
            for key, value in overrides.items():
                if key in os.environ:
                    original[key] = os.environ[key]
                os.environ[key] = value
            return self.env_config.resolve_template(template)
        finally:
            for key in overrides:
                if key in original:
                    os.environ[key] = original[key] or ""
                else:
                    os.environ.pop(key, None)
