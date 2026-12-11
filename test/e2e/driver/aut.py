import contextlib
import os
import time

import allure
import logging

import configs
import shortuuid
from tests import test_data
from configs.system import get_platform
from driver import session
from scripts.utils import local_system
from scripts.utils.failure_screenshot import attach_failure_screenshot
from scripts.utils.system_path import SystemPath
import psutil

LOG = logging.getLogger(__name__)

def _local_extras(
    app_path: SystemPath,
) -> tuple[list[str], dict[str, str]]:
    """Argv and env overrides for local repo `bin/` AUT (keycard sim dir, optional Waku fleet)."""
    env: dict[str, str] = {
        'STATUS_GO_DISABLE_SUPPORT_BOT_CONTACT_REQUEST': '1',
    }
    command_extras: list[str] = []
    local_bin = (configs.testpath.REPO_ROOT / 'bin').resolve()
    sim_dir = configs.testpath.KEYCARD_SIMULATOR_DIR
    if (
        not os.environ.get('STATUS_KEYCARD_SIM_DIR')
        and app_path.resolve().is_relative_to(local_bin)
        and sim_dir.is_dir()
    ):
        env['STATUS_KEYCARD_SIM_DIR'] = str(sim_dir.resolve())
        LOG.info('Local build: STATUS_KEYCARD_SIM_DIR=%s', env['STATUS_KEYCARD_SIM_DIR'])

    if os.environ.get('E2E_LOCAL_WAKU_FLEET', '').lower() in ('1', 'true', 'yes'):
        local_config = configs.testpath.LOCAL_WAKU_FLEETS_CONFIG.resolve()
        local_fleet = os.environ.get('STATUS_FLEET', 'status-app.test')
        command_extras = [
            '--enable-fleet-selection',
            f'--waku-fleet={local_fleet}',
            f'--waku-fleets-config={local_config}',
        ]
        env['STATUS_FLEET'] = local_fleet
        env['STATUS_FLEET_CONFIG_FILE'] = str(local_config)
    return command_extras, env


class AUT:
    def __init__(
            self,
            app_path: SystemPath = configs.AUT_PATH,
            user_data: SystemPath = None,
    ):
        self.path = app_path
        self.session = None
        self.pid = None
        self.port = None
        self._started_at = None
        self._log_offset = 0
        self.aut_id = f'AUT_{shortuuid.ShortUUID().random(length=8)}'
        self.app_data = configs.testpath.STATUS_DATA / f'app_{shortuuid.ShortUUID().random(length=10)}'
        if user_data is not None:
            user_data.copy_to(self.app_data / 'data')
        self.options = ''

    def __str__(self):
        return type(self).__qualname__

    def __enter__(self):
        return self.launch()

    def __exit__(self, exc_type, exc_value, traceback):
        if exc_type:
            try:
                self.attach()
                configs.testpath.TEST.mkdir(parents=True, exist_ok=True)
                screenshot = configs.testpath.TEST / f'{self.aut_id}.png'
                attach_failure_screenshot(screenshot, f'Screenshot on fail: {self.aut_id}')
                test_data.aut_screenshot_attached = True
            except Exception as err:
                LOG.error(err)

        self.stop()

    def disconnect(self):
        if self.session is not None:
            self.session.close()
            self.session = None

    @allure.step('Attach to the application')
    def attach(self):
        """Makes this app the one that commands go to, connecting to it first if needed."""
        if self.session is None or not self.session.is_running:
            LOG.info('Connecting to AUT: 127.0.0.1:%d', self.port)
            timeout = configs.timeouts.PROCESS_TIMEOUT_SEC_WINDOWS if get_platform() == "Windows" else configs.timeouts.PROCESS_TIMEOUT_SEC
            try:
                self.session = session.connect(self.aut_id, self.port, timeout)
            except Exception as err:
                state = 'running' if self.pid and psutil.pid_exists(self.pid) else 'exited'
                LOG.error('Failed to connect to AUT (process %s): %s', state, err)
                self._log_startup_diagnostics()
                self.stop()
                raise RuntimeError(f'{err} (process {state})') from err
            LOG.info('Connected to AUT!')
        session.activate(self.session)
        return self

    def _log_startup_diagnostics(self):
        """Records why the app did not answer on its port: how far it got, and the load around it."""
        try:
            elapsed = time.monotonic() - self._started_at if self._started_at else -1
            LOG.error('AUT startup diagnostics (aut=%s, pid=%s, port=%s, %.1fs since launch)',
                      self.aut_id, self.pid, self.port, elapsed)

            try:
                proc = psutil.Process(self.pid)
                children = proc.children(recursive=True)
                cpu = proc.cpu_times()
                LOG.error('AUT process: status=%s threads=%d cpu_user=%.1fs cpu_system=%.1fs rss=%dMB children=%s',
                          proc.status(), proc.num_threads(), cpu.user, cpu.system,
                          proc.memory_info().rss // 2 ** 20,
                          [(child.pid, child.name(), child.status()) for child in children])
            except (psutil.Error, TypeError) as err:
                LOG.error('AUT process is not inspectable: %s', err)

            holders = [(conn.pid, conn.status) for conn in psutil.net_connections('tcp')
                       if conn.laddr and conn.laddr.port == self.port]
            LOG.error('TCP connections on port %s (pid, status): %s', self.port, holders)

            memory = psutil.virtual_memory()
            others = list(psutil.process_iter())
            for other in others:
                with contextlib.suppress(psutil.Error):
                    other.cpu_percent(None)
            psutil.cpu_percent(None)
            time.sleep(0.5)
            usage = []
            for other in others:
                with contextlib.suppress(psutil.Error):
                    usage.append((other.cpu_percent(None), other.pid, other.name()))
            LOG.error('Machine: cpus=%d load=%s cpu_percent=%s available_memory=%dMB',
                      psutil.cpu_count(), os.getloadavg(), psutil.cpu_percent(None),
                      memory.available // 2 ** 20)
            LOG.error('Busiest processes (cpu %%, pid, name): %s', sorted(usage, reverse=True)[:5])

            with open(configs.AUT_LOG_FILE, 'rb') as log:
                log.seek(self._log_offset)
                output = log.read().decode(errors='replace').splitlines()
            LOG.error('Inspector reported listening: %s. AUT output since launch (%d lines, last 30):\n%s',
                      any('Inspector server listening' in line for line in output),
                      len(output), '\n'.join(line[:300] for line in output[-30:]))
        except Exception as err:  # diagnostics must never hide the connection error
            LOG.error('Could not collect AUT startup diagnostics: %s', err)

    @allure.step('Start AUT')
    def start(self):
        LOG.info('Launching AUT: %s', self.path)
        self.port = local_system.find_free_port(configs.system.AUT_PORT, 100)
        command_extras, env_overrides = _local_extras(self.path)
        command = [
            str(self.path),
            f'--datadir={self.app_data}',
            *command_extras,
            f'--LOG_LEVEL={configs.testpath.LOG_LEVEL}',
            '--api-logging',
        ]
        plugin_root = str(configs.testpath.INSPECTOR_PLUGINS)
        plugin = ''
        for name in ('libqmlinspector.dylib', 'libqmlinspector.so', 'qmlinspector.dll'):
            candidate = os.path.join(plugin_root, 'generic', name)
            if os.path.isfile(candidate):
                plugin = candidate
                break
        if not plugin:
            raise RuntimeError(
                f'Inspector plugin not found under {plugin_root}/generic. '
                'Set INSPECTOR_PLUGINS to the directory that contains generic/.'
            )
        LOG.info('Inspector plugin: %s', plugin)
        child_env = {
            **os.environ,
            **env_overrides,
            'QT_PLUGIN_PATH': os.pathsep.join(filter(None, [plugin_root, os.environ.get('QT_PLUGIN_PATH')])),
            'QT_QPA_GENERIC_PLUGINS': f'qmlinspector:{self.port}',
            'QML_INSPECTOR_ALLOW': '1',
            'STATUS_RUNTIME_TEST_MODE': '1',
        }
        LOG.info('AUT argv (%d parts): %s', len(command), command)
        try:
            with open(configs.AUT_LOG_FILE, "ab") as log:
                self._log_offset = log.tell()
                self._started_at = time.monotonic()
                self.pid = local_system.execute(command, stderr=log, stdout=log, env=child_env)
        except Exception as err:
            LOG.error('Failed to start AUT: %s', err)
            self.stop()
            raise err
        LOG.info('Launched AUT under PID: %d', self.pid)
        return self

    @allure.step('Close application')
    def stop(self):
        LOG.info('Stopping AUT: %s', self.path)
        self.disconnect()
        if not self.pid:
            return

        app_pids = local_system.get_pid_by_process_name(
            os.path.basename(str(self.path)),
            str(self.app_data),
        ) or []
        pids = {self.pid, *app_pids}
        processes = []
        for pid in pids:
            try:
                processes.append(psutil.Process(pid))
            except (psutil.NoSuchProcess, psutil.AccessDenied, psutil.ZombieProcess):
                pass
            local_system.kill_process(pid)

        _, alive = psutil.wait_procs(processes, timeout=5)
        if alive:
            LOG.warning(
                'AUT processes may still be running: %s',
                [proc.pid for proc in alive],
            )
        self.pid = None

    @allure.step("Start and attach AUT")
    def launch(self) -> 'AUT':
        self.start()
        self.attach()
        return self

    @allure.step('Restart application')
    def restart(self):
        self.stop()
        self.launch()
