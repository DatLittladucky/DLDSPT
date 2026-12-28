"""Local hub: lets the MCP server drive the house. One JSON object per line, this computer only."""
import json
import os
import socketserver
import threading

from .sim import HomeError

DEFAULT_PORT = 8765
MAX_LINE = 65536


class _Handler(socketserver.StreamRequestHandler):
    timeout = 60

    def handle(self):
        try:
            while line := self.rfile.readline(MAX_LINE):
                try:
                    req = json.loads(line)
                    name, args = req["command"], req.get("args") or {}
                    if not isinstance(name, str) or not isinstance(args, dict):
                        return
                except (ValueError, KeyError, TypeError, AttributeError):
                    return  # not our client (a browser, say): hang up
                try:
                    reply = {"ok": True, "result": self.server.home.command(name, args)}
                except HomeError as e:
                    reply = {"ok": False, "error": str(e)}
                self.wfile.write(json.dumps(reply).encode() + b"\n")
        except OSError:
            pass


class Hub(socketserver.ThreadingTCPServer):
    daemon_threads = True
    # On Windows this option would let two houses share the port.
    allow_reuse_address = os.name != "nt"

    def __init__(self, home, port=None):
        self.home = home
        if port is None:
            port = int(os.environ.get("CNS_HOME_PORT", DEFAULT_PORT))
        super().__init__(("127.0.0.1", port), _Handler)

    def start(self):
        threading.Thread(target=self.serve_forever, daemon=True).start()

    def stop(self):
        self.shutdown()
        self.server_close()
