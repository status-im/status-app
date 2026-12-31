import functools
import threading
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

_DOWNLOAD_PATH = '/download.bin'
_DOWNLOAD_BODY = b'e2e'


class _QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self, fmt, *args):
        return

    def _is_download(self) -> bool:
        return self.path.split('?', 1)[0] == _DOWNLOAD_PATH

    def _send_download_headers(self) -> None:
        self.send_response(200)
        self.send_header('Content-Type', 'application/octet-stream')
        self.send_header('Content-Disposition', 'attachment; filename="e2e.bin"')
        self.send_header('Content-Length', str(len(_DOWNLOAD_BODY)))
        self.end_headers()

    def do_HEAD(self):
        if self._is_download():
            self._send_download_headers()
            return
        super().do_HEAD()

    def do_GET(self):
        if self._is_download():
            self._send_download_headers()
            self.wfile.write(_DOWNLOAD_BODY)
            return
        super().do_GET()


class LocalBrowserPages:
    """Serves static pages for in-app browser e2e."""

    def __init__(self, directory: Path):
        handler = functools.partial(_QuietHandler, directory=str(directory))
        self._httpd = ThreadingHTTPServer(('127.0.0.1', 0), handler)
        self._thread = threading.Thread(target=self._httpd.serve_forever, daemon=True)

    @property
    def origin(self) -> str:
        host, port = self._httpd.server_address
        return f'http://{host}:{port}'

    def start(self) -> 'LocalBrowserPages':
        self._thread.start()
        return self

    def stop(self) -> None:
        self._httpd.shutdown()
        self._httpd.server_close()
