import faulthandler
import multiprocessing
import os
import time
from datetime import datetime
from pathlib import Path
from typing import Any, List, Optional, TextIO

import pytest

from .config import get_config, setup_logging, log_test_start, log_test_end
from .config.logging_config import get_logger, LoggingConfig
from .support.screenshot import save_screenshot, save_page_source
from support.android_logcat import filtered_logcat_entries, format_logcat_entry
from support.app_foreground import foreground_package
from core import collection_order, peer_containers
from core.stash_keys import MULTI_DEVICE_MANAGERS_KEY, PEER_REFUSED_KEY
from core.capacity_reserver import set_shared_pending_counter
from core.shared_counter import FileBasedCounter, create_shared_counter
from support.platform import target_platform


# Expose fixture modules without star imports
pytest_plugins = [
    "fixtures.onboarding_fixture",
    "fixtures.multi_device_fixtures",
]


# Note: Device attachment is now handled by StepMixin._init_devices() called in tests
# The autouse fixture was removed due to async event loop conflicts with request.getfixturevalue()


_logging_setup = None
_saved_failure_logs: List[Path] = []
_bs_pending_counter = None
_counter_manager: Optional[Any] = None
_faulthandler_log: Optional[TextIO] = None


def _install_faulthandler(reports_dir: Path) -> None:
    """Periodically dump stacks of ALL threads when E2E_FAULTHANDLER_INTERVAL>0.

    Diagnostic for hangs in pytest-asyncio _scoped_runner shutdown: when
    loop.shutdown_default_executor() blocks because a worker thread is
    mid-call, the dumps reveal which thread and what it's waiting on.
    Opt-in to keep normal runs quiet.
    """
    global _faulthandler_log
    interval_s = int(os.environ.get("E2E_FAULTHANDLER_INTERVAL", "0"))
    if interval_s <= 0:
        return

    log_path = reports_dir / "faulthandler.log"
    _faulthandler_log = open(log_path, "a", buffering=1)
    faulthandler.enable(file=_faulthandler_log, all_threads=True)
    faulthandler.dump_traceback_later(
        timeout=interval_s,
        repeat=True,
        file=_faulthandler_log,
    )
    get_logger("conftest").info(
        "faulthandler thread dumps: every %ds → %s", interval_s, log_path,
    )


def _shutdown_faulthandler() -> None:
    global _faulthandler_log
    try:
        faulthandler.cancel_dump_traceback_later()
    except Exception:
        pass
    if _faulthandler_log is not None:
        try:
            _faulthandler_log.close()
        finally:
            _faulthandler_log = None


def _extract_summary_details(test_report) -> dict[str, str | int | None]:
    result = {"path": None, "lineno": None, "message": "Unknown error"}

    longrepr = getattr(test_report, "longrepr", None)
    if not longrepr:
        return result

    reprcrash = getattr(longrepr, "reprcrash", None)
    if reprcrash:
        result["path"] = getattr(reprcrash, "path", None)
        result["lineno"] = getattr(reprcrash, "lineno", None)
        message = getattr(reprcrash, "message", None)
        if message:
            result["message"] = message
            return result

        if isinstance(reprcrash, tuple) and len(reprcrash) >= 3:
            result["message"] = reprcrash[2]
            return result

    longreprtext = getattr(longrepr, "longreprtext", None)
    if longreprtext:
        last_line = _last_nonempty_line(longreprtext)
        if last_line:
            result["message"] = last_line
            return result

    last_line = _last_nonempty_line(str(longrepr))
    if last_line:
        result["message"] = last_line

    return result


def _last_nonempty_line(text: str) -> str | None:
    text = (text or "").strip()
    if not text:
        return None

    for line in reversed(text.splitlines()):
        line = line.strip()
        if line:
            return line

    return None


def pytest_configure(config):
    global _logging_setup, _counter_manager
    config_obj: Optional[Any] = None

    # Normalize CLI --env to CURRENT_TEST_ENVIRONMENT so all components agree
    try:
        cli_env = getattr(config.option, "env", None)
        if cli_env:
            os.environ["CURRENT_TEST_ENVIRONMENT"] = cli_env
            os.environ["TEST_ENVIRONMENT"] = cli_env
    except Exception:
        # Do not block test runs if normalization fails
        pass

    try:
        config_obj = get_config(refresh=True)

        reports_dir = Path(config_obj.reports_dir)
        logs_dir = Path(config_obj.logs_dir)
        enable_xml_report = config_obj.enable_xml_report
        enable_html_report = config_obj.enable_html_report

        logging_cfg = LoggingConfig(
            logs_dir=str(logs_dir),
            console_level=config_obj.logging_level,
            file_level=config_obj.logging_level,
        )
        _logging_setup = setup_logging(logging_cfg)

        logger = get_logger("conftest")
        logger.info(
            "Using reports directory from %s config: %s",
            config_obj.environment_name,
            reports_dir,
        )

    except Exception as e:
        # Simplified fallback using defaults
        reports_dir = Path("reports")
        enable_xml_report = True
        enable_html_report = True

        _logging_setup = setup_logging()

        logger = get_logger("conftest")
        logger.warning("Using default configuration: %s", e)
        logger.warning("Ensure YAML config files are properly set up")

    reports_dir.mkdir(parents=True, exist_ok=True)

    _install_faulthandler(reports_dir)

    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")

    if not hasattr(config.option, "xmlpath") or not config.option.xmlpath:
        if enable_xml_report:
            xml_report = reports_dir / f"pytest_results_{timestamp}.xml"
            config.option.xmlpath = str(xml_report)

    if not hasattr(config.option, "htmlpath") or not config.option.htmlpath:
        if enable_html_report:
            html_report = reports_dir / f"pytest_report_{timestamp}.html"
            config.option.htmlpath = str(html_report)
            config.option.self_contained_html = True

    # Allure results directory (allure-pytest generates JSON here)
    if not getattr(config.option, "allure_report_dir", None):
        allure_dir = reports_dir / "allure-results"
        allure_dir.mkdir(parents=True, exist_ok=True)
        config.option.allure_report_dir = str(allure_dir)

    logger = _logging_setup["loggers"]["main"] if _logging_setup else None
    if logger:
        logger.info("Automatic report generation enabled:")
        if hasattr(config.option, "xmlpath") and config.option.xmlpath:
            logger.info("  XML report: %s", config.option.xmlpath)
        if hasattr(config.option, "htmlpath") and config.option.htmlpath:
            logger.info("  HTML report: %s", config.option.htmlpath)
        if getattr(config.option, "allure_report_dir", None):
            logger.info("  Allure results: %s", config.option.allure_report_dir)

    global _bs_pending_counter, _counter_manager

    if not hasattr(config, "workerinput"):
        # Main process: create file-based shared counter
        try:
            config_obj = get_config()
            base_dir = Path(config_obj.reports_dir).parent / ".shared"
        except Exception:
            base_dir = Path("reports") / ".shared"
        
        counter = create_shared_counter(base_dir=base_dir)
        _bs_pending_counter = counter
        _counter_manager = None
        set_shared_pending_counter(counter)
    else:
        # Worker process: create counter pointing to same file
        counter_path = config.workerinput.get("bs_pending_counter_path")
        if counter_path:
            counter = FileBasedCounter(Path(counter_path), initial_value=0)
            _bs_pending_counter = counter
            set_shared_pending_counter(counter)
        else:
            _bs_pending_counter = None
            set_shared_pending_counter(None)


def pytest_addoption(parser):
    parser.addoption(
        "--env",
        action="store",
        default="browserstack",
        help="Test environment defined in config/environments (e.g. local, browserstack)",
    )


@pytest.fixture(scope="session")
def test_environment(request):
    return request.config.getoption("--env")


def pytest_configure_node(node):
    """Share counter file path with worker nodes."""
    if _bs_pending_counter is not None and hasattr(_bs_pending_counter, "_file_path"):
        node.workerinput["bs_pending_counter_path"] = str(_bs_pending_counter._file_path)


def pytest_unconfigure(config):
    """Cleanup shared counter."""
    _shutdown_faulthandler()
    set_shared_pending_counter(None)
    globals()["_bs_pending_counter"] = None
    global _counter_manager
    _counter_manager = None


@pytest.fixture(scope="function")
def performance_tracker(request):
    if not _logging_setup:
        return None

    tracker = _logging_setup["performance_tracker"]()

    if hasattr(tracker, "context"):
        tracker.context = tracker.context or {}
        tracker.context.update(
            {
                "test_name": request.node.name,
                "test_module": request.node.module.__name__
                if request.node.module
                else "unknown",
            }
        )

    return tracker


@pytest.hookimpl(tryfirst=True)
def pytest_runtest_setup(item):
    refused = item.stash.get(PEER_REFUSED_KEY, None)
    if refused:
        pytest.fail(refused, pytrace=False)

    test_name = item.name
    test_file = item.location[0] if item.location else "unknown"

    log_test_start(
        test_name,
        test_file=test_file,
        markers=[mark.name for mark in item.iter_markers()],
    )


def pytest_itemcollected(item):
    device_count_marker = item.get_closest_marker("device_count")
    if device_count_marker:
        count = None
        if device_count_marker.args:
            count = device_count_marker.args[0]
        elif "count" in device_count_marker.kwargs:
            count = device_count_marker.kwargs["count"]
        elif "value" in device_count_marker.kwargs:
            count = device_count_marker.kwargs["value"]
        if count == 1:
            item.add_marker(pytest.mark.single_device)


# trylast so -m deselection has already run.
@pytest.hookimpl(trylast=True)
def pytest_collection_modifyitems(config, items):
    # Before anything else: loadscope hands modules out in collection order, so
    # the longest must be first or a worker starts it once the others are idle.
    # Deselection below only removes items, which keeps this order intact.
    items[:] = collection_order.heaviest_first(items)

    on_ios = target_platform(config.getoption("--env")) == "ios"

    for item in items:
        xfail_ios = item.get_closest_marker("xfail_ios")
        if xfail_ios and on_ios:
            reason = xfail_ios.args[0] if xfail_ios.args else xfail_ios.kwargs.get("reason", "")
            item.add_marker(pytest.mark.xfail(reason=reason, strict=False))

    unrunnable = peer_containers.unrunnable_peer_items(
        items, bool(config.option.collectonly)
    )
    if not unrunnable:
        return
    remaining = [i for i in items if not any(i is u for u in unrunnable)]
    message = peer_containers.peer_provisioning_error(unrunnable)
    if not remaining:
        # Nothing would run at all. Refusing beats a lane that reports green
        # having executed nothing. The refusal is per item, not a raise here:
        # under xdist this hook runs on a worker and an exception is INTERNALERROR.
        for item in unrunnable:
            item.stash[PEER_REFUSED_KEY] = message
        return
    # Selections like -m portrait mix peer and non-peer tests; dropping the
    # peer half keeps the rest runnable without a peer image.
    get_logger("conftest").warning("Deselected %d test(s) that need a status-backend peer: %s", len(unrunnable), message)
    config.hook.pytest_deselected(items=unrunnable)
    items[:] = remaining


def pytest_runtest_teardown(item, nextitem):
    test_name = item.name

    # Determine test success from the test result
    success = True
    is_xfail = False
    is_skip = False
    duration_ms = 0

    # The setup report decides when setup did not pass, since no call ran in
    # this execution (a rerun keeps the previous execution's call report).
    # Otherwise the call report decides. An xfail reports as skipped with
    # wasxfail, a plain skip as skipped without it.
    rep_setup = getattr(item, "rep_setup", None)
    rep = rep_setup if rep_setup is not None and not rep_setup.passed else getattr(item, "rep_call", None)
    if rep is not None:
        success = rep.passed
        is_xfail = rep.skipped and getattr(rep, "wasxfail", None) is not None
        is_skip = rep.skipped and not is_xfail

    if hasattr(item, "_test_start_time"):
        duration = datetime.now() - item._test_start_time
        duration_ms = int(duration.total_seconds() * 1000)

    log_test_end(test_name, success, duration_ms, xfail=is_xfail, skipped=is_skip)
    _apply_test_cooldown(item)


def _apply_test_cooldown(item) -> None:
    env_name = getattr(item.config, "getoption", lambda *_: None)("--env")
    if env_name != "browserstack":
        return

    cooldown_raw = os.getenv("TEST_COOLDOWN_SECONDS", "0")
    try:
        cooldown_seconds = float(cooldown_raw)
    except (TypeError, ValueError):
        cooldown_seconds = 0.0

    if cooldown_seconds <= 0:
        return

    logger = get_logger("conftest")
    logger.debug("Cooldown after test: %.1fs", cooldown_seconds)
    time.sleep(cooldown_seconds)



def _resolve_failure_drivers(item):
    """All drivers worth capturing from, deduped: test instance (plain tests),
    instance.device (StepMixin), and every stash session manager (multi-device
    secondaries included)."""
    found = []
    seen = set()

    def add(label, drv):
        if drv is not None and id(drv) not in seen:
            seen.add(id(drv))
            found.append((label, drv))

    inst = getattr(item, "instance", None)
    if inst is not None:
        add("", getattr(inst, "driver", None))
        device = getattr(inst, "device", None)
        if device is not None:
            add("", getattr(device, "driver", None))
    if hasattr(item, "stash"):
        for session_managers, _pool, _environment in item.stash.get(
            MULTI_DEVICE_MANAGERS_KEY, []
        ):
            for name, session_manager in session_managers.items():
                add(name, getattr(session_manager, "driver", None))
    return found


def _capture_failure_artifacts(item, rep):
    """Capture screenshot + page source + Appium logs for a failed phase.

    Runs in whichever phase failed (setup/call/teardown) so the captured state
    is the failure's, not whatever teardown left behind. A capture-miss is a
    WARNING so misses are countable from logs."""
    log = get_logger("conftest")
    try:
        drivers = _resolve_failure_drivers(item)
        if not drivers:
            log.warning(
                "failure-evidence: no driver resolvable for %s (%s phase)",
                getattr(item, "name", "test"), getattr(rep, "when", "?"),
            )
            return

        try:
            config_obj = get_config()
            screenshots_dir = config_obj.screenshots_dir or "screenshots"
            logs_dir = config_obj.logs_dir or "logs"
        except Exception:
            screenshots_dir = "screenshots"
            logs_dir = "logs"

        captured_any = False
        for dev_label, driver in drivers:
            test_id = getattr(item, "name", "test") + (
                f"__{rep.when}" if getattr(rep, "when", None) else ""
            ) + (f"__{dev_label}" if dev_label else "")

            s_path = None
            x_path = None
            try:
                s_path = save_screenshot(driver, str(screenshots_dir), f"FAILED_{test_id}")
            except Exception:
                pass
            try:
                x_path = save_page_source(driver, str(screenshots_dir), f"FAILED_{test_id}")
            except Exception:
                pass
            if s_path:
                log.info(f"Saved failure screenshot: {s_path}")
                captured_any = True
            if x_path:
                log.info(f"Saved failure page source: {x_path}")
                captured_any = True

            try:
                package = foreground_package(driver) or "unknown"
                log.info("Failure current_package for %s: %s", test_id, package)
                package_path = Path(screenshots_dir) / f"FAILED_{test_id}_package.txt"
                Path(screenshots_dir).mkdir(parents=True, exist_ok=True)
                package_path.write_text(package + "\n", encoding="utf-8")
                log.info(f"Saved failure current_package: {package_path}")
                captured_any = True
            except Exception as package_err:
                log.warning(f"Failed to record current_package for {test_id}: {package_err}")

            try:
                import allure
                if s_path:
                    allure.attach.file(
                        str(s_path),
                        name=f"screenshot_{test_id}",
                        attachment_type=allure.attachment_type.PNG,
                    )
                if x_path:
                    allure.attach.file(
                        str(x_path),
                        name=f"page_source_{test_id}",
                        attachment_type=allure.attachment_type.XML,
                    )
            except Exception as attach_err:
                log.debug(f"Allure attach failed for {test_id}: {attach_err}")

            log_paths: List[Path] = []
            try:
                log_types = set(getattr(driver, "log_types", []) or [])
            except Exception:
                log_types = set()
            desired_types = [t for t in ("server", "logcat") if t in log_types]
            if "logcat" not in desired_types:
                desired_types.append("logcat")
            if desired_types:
                logs_root = Path(logs_dir)
                logs_root.mkdir(parents=True, exist_ok=True)
                for log_type in desired_types:
                    try:
                        if log_type == "logcat":
                            entries = filtered_logcat_entries(driver)
                        else:
                            entries = driver.get_log(log_type) or []
                    except Exception as err:
                        log.warning(f"Failed to fetch '{log_type}' log for {test_id}: {err}")
                        continue
                    if not entries:
                        continue
                    log_file = logs_root / f"FAILED_{test_id}_{log_type}.log"
                    try:
                        with log_file.open("w", encoding="utf-8") as handle:
                            for entry in entries:
                                if log_type == "logcat":
                                    handle.write(format_logcat_entry(entry) + "\n")
                                else:
                                    timestamp = entry.get("timestamp") or entry.get("time") or ""
                                    level = entry.get("level") or ""
                                    message = entry.get("message") or ""
                                    handle.write(f"{timestamp}\t{level}\t{message}\n")
                        log.info(f"Saved failure {log_type} log: {log_file}")
                        log_paths.append(log_file)
                    except Exception as err:
                        log.warning(f"Failed to persist {log_type} log for {test_id}: {err}")
            if log_paths:
                captured_any = True
                global _saved_failure_logs
                _saved_failure_logs.extend(log_paths)

        state = getattr(item, "_failure_evidence_state", None)
        if captured_any:
            if state is not None:
                state["saved"] = True
            setattr(item, "_failure_artifacts_saved", True)
        else:
            log.warning(
                "failure-evidence: drivers resolved but nothing captured for %s (%s phase)",
                getattr(item, "name", "test"), getattr(rep, "when", "?"),
            )
    except Exception as e:
        log.warning(f"Artifact capture failed: {e}")


@pytest.hookimpl(tryfirst=True, hookwrapper=True)
def pytest_runtest_makereport(item, call):
    outcome = yield
    rep = outcome.get_result()

    setattr(item, "rep_" + rep.when, rep)

    # Failure evidence is captured in the phase that failed, before any
    # stash gating or teardown mutation (single- and multi-device alike).
    # Keyed per rerun execution (pytest-rerunfailures reuses the item), and a
    # zero-capture attempt may retry in a later phase of the same execution.
    if rep.failed:
        execution = getattr(item, "execution_count", 0)
        state = getattr(item, "_failure_evidence_state", None)
        if state is None or state.get("execution") != execution:
            state = {"execution": execution, "saved": False}
            item._failure_evidence_state = state
        if not state["saved"]:
            _capture_failure_artifacts(item, rep)

    if rep.when == "call":
        logger = get_logger("conftest")
        if hasattr(item, "stash"):
            stash_entries = item.stash.get(MULTI_DEVICE_MANAGERS_KEY, [])
            if not stash_entries:
                logger.debug(
                    "Multi-device hook (call phase): stash not yet populated; will retry in teardown"
                )
        else:
            logger.debug("Multi-device hook (call phase) skipped: item has no stash attribute")
        return

    # Perform final reporting during teardown, after fixtures have finished
    if rep.when != "teardown":
        return

    if not hasattr(item, "stash"):
        logger = get_logger("conftest")
        logger.debug("Multi-device hook skipped in teardown: item has no stash attribute")
        return

    stash_entries = item.stash.get(MULTI_DEVICE_MANAGERS_KEY, [])
    if not stash_entries:
        logger = get_logger("conftest")
        logger.debug("Multi-device hook skipped in teardown: no multi_device_managers in stash")
        return

    import asyncio
    from core.session_manager import SessionManager
    logger = get_logger("conftest")

    rep_setup = getattr(item, "rep_setup", None)
    rep_call = getattr(item, "rep_call", None)
    rep_teardown = getattr(item, "rep_teardown", None)

    failure_report = None
    skipped_report = None
    for report in (rep_setup, rep_call, rep_teardown):
        if report and report.failed:
            failure_report = report
            break
        if report and report.skipped and skipped_report is None:
            skipped_report = report

    global_failed = failure_report is not None
    global_skipped = (not global_failed) and skipped_report is not None
    global_reason = None
    if global_failed and failure_report and failure_report.longrepr:
        try:
            reprcrash = getattr(failure_report.longrepr, "reprcrash", None)
            global_reason = getattr(reprcrash, "message", None) if reprcrash else None
            if not global_reason:
                global_reason = str(failure_report.longrepr)
        except Exception:
            global_reason = str(failure_report.longrepr)
    elif global_skipped and skipped_report and skipped_report.longrepr:
        try:
            reprcrash = getattr(skipped_report.longrepr, "reprcrash", None)
            global_reason = getattr(reprcrash, "message", None) if reprcrash else None
            if not global_reason:
                global_reason = str(skipped_report.longrepr)
        except Exception:
            global_reason = str(skipped_report.longrepr)

    for session_managers, pool, environment in stash_entries:
        # Always cleanup (all environments)
        try:
            try:
                loop = asyncio.get_running_loop()
                loop_running = True
            except RuntimeError:
                loop = asyncio.get_event_loop()
                loop_running = False

            if loop_running:
                cleanup_loop = asyncio.new_event_loop()
                try:
                    cleanup_loop.run_until_complete(pool.cleanup())
                    logger.debug("Completed cleanup for pool (env=%s)", environment)
                finally:
                    cleanup_loop.close()
            else:
                if loop.is_closed():
                    loop = asyncio.new_event_loop()
                    asyncio.set_event_loop(loop)
                loop.run_until_complete(pool.cleanup())
                logger.debug("Completed cleanup for pool (env=%s)", environment)
        except Exception as e:
            logger.warning("Failed to cleanup pool in hook: %s", e)

        # Only report status for BrowserStack
        if environment != "browserstack":
            logger.debug("Skipping status reporting for environment: %s", environment)
            continue

        test_passed = not global_failed and not global_skipped
        
        for name, session_manager in session_managers.items():
            if global_skipped:
                report_status = "skipped"
                report_reason = global_reason
            else:
                report_status = "passed" if test_passed else "failed"
                report_reason = global_reason if global_failed else None

            session_id = session_manager.session_id

            if not session_id and hasattr(session_manager, "driver") and session_manager.driver:
                session_id = getattr(session_manager.driver, "session_id", None)
                if session_id:
                    session_manager._session_id = session_id
                    logger.debug(
                        "Captured session_id for %s from driver during reporting",
                        name,
                    )

            if session_id:
                try:
                    session_manager.provider.report_session_status_via_api(
                        session_id, report_status, report_reason
                    )
                    logger.debug(
                        "Reported status '%s' for %s (session: %s)",
                        report_status,
                        name,
                        session_id[:8] if len(session_id) > 8 else session_id,
                    )
                except Exception as e:
                    logger.warning(
                        "Failed to report final status for %s via REST API: %s",
                        name,
                        e,
                    )
            else:
                logger.warning(
                    "Cannot report status for %s: no session_id available. "
                    "Session may remain 'running' on BrowserStack.",
                    name,
                )



def pytest_terminal_summary(terminalreporter, exitstatus, config):
    if not _logging_setup:
        return

    logger = _logging_setup["loggers"]["main"]

    passed = len(terminalreporter.stats.get("passed", []))
    failed = len(terminalreporter.stats.get("failed", []))
    skipped = len(terminalreporter.stats.get("skipped", []))
    errors = len(terminalreporter.stats.get("error", []))

    total = passed + failed + skipped + errors

    logger.info("=" * 60)
    logger.info("TEST EXECUTION SUMMARY")
    logger.info("=" * 60)
    logger.info("Total tests: %s", total)
    logger.info("Passed: %s", passed)
    logger.info("Failed: %s", failed)
    logger.info("Skipped: %s", skipped)
    logger.info("Errors: %s", errors)

    if total > 0:
        success_rate = (passed / total) * 100
        logger.info("Success rate: %.1f%%", success_rate)

    logger.info("Reports Generated:")
    if hasattr(config.option, "xmlpath") and config.option.xmlpath:
        xml_file = Path(config.option.xmlpath)
        if xml_file.exists():
            logger.info("  XML report: %s", xml_file)
        else:
            logger.warning("  XML report expected but not found: %s", xml_file)

    if hasattr(config.option, "htmlpath") and config.option.htmlpath:
        html_file = Path(config.option.htmlpath)
        if html_file.exists():
            logger.info("  HTML report: %s", html_file)
        else:
            logger.warning("  HTML report expected but not found: %s", html_file)

    logger.info("=" * 60)

    if failed > 0:
        logger.warning("%s test(s) failed. Check reports for details.", failed)

        failed_tests = terminalreporter.stats.get("failed", [])
        for test_report in failed_tests[:5]:
            test_name = test_report.nodeid.split("::")[-1]
            details = _extract_summary_details(test_report)
            logger.error("  %s: %s", test_name, details["message"])

        if len(failed_tests) > 5:
            logger.error(f"  ... and {len(failed_tests) - 5} more failures")

    if errors > 0:
        logger.error("%s test(s) had errors. Check reports for details.", errors)

        error_tests = terminalreporter.stats.get("error", [])
        for test_report in error_tests[:3]:
            test_name = test_report.nodeid.split("::")[-1]
            details = _extract_summary_details(test_report)
            logger.error("  %s: %s", test_name, details["message"])

        if len(error_tests) > 3:
            logger.error(f"  ... and {len(error_tests) - 3} more errors")

    if passed == total and total > 0:
        logger.info("All tests passed successfully!")

    logger.info("=" * 60)

    if _saved_failure_logs:
        logger.info("Failure log artifacts:")
        for path in _saved_failure_logs:
            logger.info("  %s", path)


def pytest_sessionstart(session):
    """Click-contract lint at collection: a violation fails the session before
    any device time is spent. Standalone: python3 scripts/check_click_contract.py

    Loaded by explicit file path (not module import): the scripts/ package name
    is a namespace merged with the repo-root scripts/, so import-by-name is one
    stray __init__.py away from breaking. The lint anchors its own scan root."""
    if hasattr(session.config, "workerinput"):
        return  # xdist worker — the controller already ran the lint
    import importlib.util
    lint_path = Path(__file__).parent / "scripts" / "check_click_contract.py"
    spec = importlib.util.spec_from_file_location("_click_contract_lint", lint_path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    if mod.main():
        raise pytest.UsageError(
            "click-contract violations (see above) — branch on try_click, never on click()"
        )
