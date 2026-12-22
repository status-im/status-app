import logging
import os
import subprocess
from pathlib import Path

import allure

import configs
from scripts.utils.system_path import file_uri

LOG = logging.getLogger(__name__)

_SECOND_INSTANCE_TIMEOUT_SEC = 180

# Smallest PDF a viewer accepts; the test checks the Tab, not the rendering.
_PDF = (
    b'%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n'
    b'2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n'
    b'3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\n'
    b'trailer<</Root 1 0 R>>\n%%EOF\n'
)


def sample_file(directory: Path, stem: str = 'open-with-sample') -> Path:
    path = directory / f'{stem}.pdf'
    path.write_bytes(_PDF)
    return path


def app_bundle() -> Path:
    """The .app the AUT runs from: macOS hands a file to an app by its bundle."""
    for candidate in [Path(configs.AUT_PATH), *Path(configs.AUT_PATH).parents]:
        if candidate.suffix == '.app':
            return candidate
    raise RuntimeError(f'AUT_PATH is not inside an .app bundle: {configs.AUT_PATH}')


@allure.step('Open {path} with Status, as Finder does')
def open_with_status(path: Path) -> None:
    subprocess.run(['open', '-a', str(app_bundle()), str(path)], check=True, timeout=30)


@allure.step('Hand {path} to the running Status')
def open_via_running_instance(aut, path: Path) -> None:
    _run_second_instance(aut, f'--uri={file_uri(path)}')


@allure.step('Hand {path} to the running Status, as a file manager does')
def open_via_file_manager(aut, path: Path) -> None:
    """A local file arrives as its bare path: a .desktop entry's %U on Linux,
    the "%1" of the registered open command on Windows."""
    _run_second_instance(aut, str(path))


def _run_second_instance(aut, argument: str) -> None:
    command = [
        str(aut.path),
        f'--datadir={aut.app_data}',
        f'--LOG_LEVEL={configs.testpath.LOG_LEVEL}',
        argument,
    ]
    env = os.environ.copy()
    env.pop('QT_QPA_GENERIC_PLUGINS', None)
    LOG.info('Second instance argv: %d parts', len(command))
    with open(configs.AUT_LOG_FILE, 'ab') as log:
        try:
            completed = subprocess.run(
                command,
                stdout=log,
                stderr=log,
                env=env,
                timeout=_SECOND_INSTANCE_TIMEOUT_SEC,
                check=False,
            )
        except subprocess.TimeoutExpired:
            raise AssertionError(
                'The second Status process did not exit after handing over the file'
            ) from None
    assert completed.returncode == 0, (
        f'Second Status process exited with {completed.returncode}'
    )
